//! Keep the first available agent in order: Claude, Codex, OpenCode.
//!
//! Usage: `rex-agent-tab SHELL_BLOCK WINDOW` picks an agent and execs it, or
//! `rex-agent-tab agent NAME` execs the named one.

use serde_json::{json, Value};
use std::env;
use std::io::{self, BufRead, BufReader, Read, Write};
use std::os::unix::process::CommandExt;
use std::path::Path;
use std::process::{exit, ChildStdin, ChildStdout, Command, Stdio};
use std::sync::mpsc;
use std::thread;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

// Antigravity's usage check remains available in `exhausted` while it is disabled.
const PREFERENCE: [&str; 2] = ["claude", "codex"];
const USAGE_TIMEOUT: Duration = Duration::from_secs(10);

const CLAUDE_USAGE: &[&str] = &[
    "claude", "-p", "--safe-mode", "--no-session-persistence",
    "--verbose", "--output-format", "stream-json", "--", "/usage",
];
const AGY_USAGE: &[&str] = &["agy", "--output-format", "stream-json", "--print-timeout", "8s", "-p=/usage"];

fn now() -> f64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0.0, |d| d.as_secs_f64())
}

/// Whether a reset time is still ahead; a missing one counts as ahead.
fn future(stamp: &Value) -> Option<bool> {
    match stamp {
        Value::Null => Some(true),
        Value::String(s) if s.is_empty() => Some(true),
        Value::String(s) => Some(s.parse::<jiff::Timestamp>().ok()? > jiff::Timestamp::now()),
        _ => None,
    }
}

fn claude_exhausted(events: &[Value]) -> Option<bool> {
    let mut model = String::new();
    for event in events {
        if event["subtype"] == "init" {
            model = event["model"].as_str().unwrap_or("").to_lowercase().replace('.', "-");
        }
        for meter in event["usage_report"]["rate_limits"]["limits"].as_array().into_iter().flatten() {
            if meter["percent"].as_f64().unwrap_or(0.0) < 100.0 || !future(&meter["resets_at"])? {
                continue;
            }
            let scope = &meter["scope"];
            let family = scope["model"]["display_name"].as_str().unwrap_or("").to_lowercase().replace([' ', '.'], "-");
            let surface = scope["surface"]["display_name"].as_str().unwrap_or("Claude Code");
            if (family.is_empty() || model.contains(&family)) && surface.eq_ignore_ascii_case("claude code") {
                return Some(true);
            }
        }
    }
    Some(false)
}

/// Exhausted only when no model group has quota left.
fn agy_exhausted(events: &[Value]) -> Option<bool> {
    let groups: Vec<&Value> = events
        .iter()
        .flat_map(|e| e["command"]["data"]["groups"].as_array().into_iter().flatten())
        .collect();
    for group in &groups {
        let mut empty = false;
        for bucket in group["buckets"].as_array().into_iter().flatten() {
            if bucket["remaining_fraction"].as_f64().unwrap_or(0.0) <= 0.0 && future(&bucket["reset_time"])? {
                empty = true;
                break;
            }
        }
        if !empty {
            return Some(false);
        }
    }
    Some(!groups.is_empty())
}

fn codex_exhausted(report: &Value) -> Option<bool> {
    if let Some(allowed) = report["ordinaryUsageAllowed"].as_bool() {
        return Some(!allowed);
    }
    let by_id = &report["rateLimitsByLimitId"]["codex"];
    let quota = if by_id.as_object().is_some_and(|o| !o.is_empty()) { by_id } else { &report["rateLimits"] };
    if quota["spendControlReached"] == true {
        return Some(true);
    }
    for window in [&quota["primary"], &quota["secondary"]] {
        if !window.is_object() || window.get("usedPercent")?.as_f64()? < 100.0 {
            continue;
        }
        match window.get("resetsAt") {
            None | Some(Value::Null) => return Some(true),
            Some(resets_at) if resets_at.as_f64()? > now() => return Some(true),
            Some(_) => {}
        }
    }
    Some(false)
}

/// Runs `argv`, handing its pipes to `talk`, and gives up after `USAGE_TIMEOUT`.
/// A one-shot command must also exit successfully; an interactive one is killed once `talk` returns.
fn supervised<T: Send + 'static>(
    argv: &[&str],
    interactive: bool,
    talk: impl FnOnce(Option<ChildStdin>, ChildStdout) -> Option<T> + Send + 'static,
) -> Option<T> {
    let mut child = Command::new(argv[0])
        .args(&argv[1..])
        .stdin(if interactive { Stdio::piped() } else { Stdio::null() })
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .ok()?;
    let (stdin, stdout) = (child.stdin.take(), child.stdout.take().expect("stdout is piped"));
    let (done, result) = mpsc::channel();
    thread::spawn(move || done.send(talk(stdin, stdout)));
    let out = result.recv_timeout(USAGE_TIMEOUT).ok().flatten();
    if interactive || out.is_none() {
        let _ = child.kill();
    }
    let status = child.wait().ok()?;
    out.filter(|_| interactive || status.success())
}

fn stream_json(argv: &[&str]) -> Option<Vec<Value>> {
    let text = supervised(argv, false, |_, mut stdout| {
        let mut text = String::new();
        stdout.read_to_string(&mut text).ok()?;
        Some(text)
    })?;
    text.lines()
        .filter(|line| !line.trim().is_empty())
        .map(|line| serde_json::from_str(line).ok())
        .collect()
}

fn codex_usage() -> Option<Value> {
    supervised(&["codex", "app-server", "--stdio"], true, |stdin, stdout| {
        let mut stdin = stdin?;
        let mut lines = BufReader::new(stdout).lines();
        let mut send = |message: Value| -> Option<()> {
            writeln!(stdin, "{message}").ok()?;
            stdin.flush().ok()
        };
        let mut response = |id: i64| -> Option<Value> {
            for line in lines.by_ref() {
                let message: Value = serde_json::from_str(&line.ok()?).ok()?;
                if message["id"] == id {
                    return match message.get("error") {
                        Some(_) => None,
                        None => message.get("result").cloned(),
                    };
                }
            }
            None
        };

        send(json!({"id": 1, "method": "initialize", "params": {
            "clientInfo": {"name": "rex-agent-tab", "version": "1"}}}))?;
        response(1)?;
        send(json!({"method": "initialized"}))?;
        send(json!({"id": 2, "method": "account/rateLimits/read", "params": {}}))?;
        response(2)
    })
}

/// Online but quota unknown: treat the agent as usable.
fn exhausted(agent: &str) -> bool {
    let verdict = match agent {
        "claude" => stream_json(CLAUDE_USAGE).and_then(|events| claude_exhausted(&events)),
        "agy" => stream_json(AGY_USAGE).and_then(|events| agy_exhausted(&events)),
        "codex" => codex_usage().and_then(|report| codex_exhausted(&report)),
        _ => None,
    };
    verdict.unwrap_or(false)
}

fn choose() -> &'static str {
    let out: Vec<bool> = thread::scope(|scope| {
        let checks: Vec<_> = PREFERENCE.iter().map(|agent| scope.spawn(|| exhausted(agent))).collect();
        checks.into_iter().map(|check| check.join().unwrap_or(false)).collect()
    });
    PREFERENCE.iter().zip(out).find(|(_, spent)| !spent).map_or("opencode", |(agent, _)| agent)
}

fn online() -> bool {
    let probe = Command::new("curl")
        .args(["-q", "-sS", "--max-time", "2", "--output", "/dev/null",
               "--write-out", "%{http_code}", "http://cp.cloudflare.com/generate_204"])
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output();
    // A captive portal answers with a redirect or a sign-in page, never 204.
    probe.is_ok_and(|p| p.status.success() && p.stdout == b"204")
}

fn login_shell() -> io::Error {
    let shell = env::var("SHELL").ok().filter(|s| !s.is_empty()).unwrap_or_else(|| "/bin/zsh".into());
    let name = Path::new(&shell).file_name().unwrap_or_default().to_string_lossy().into_owned();
    Command::new(&shell).arg0(format!("-{name}")).exec()
}

/// Execs the agent; returns only if that failed.
fn launch_agent(agent: &str) -> io::Error {
    match agent {
        "codex" => Command::new("codex").arg("--approve-for-me").exec(),
        "claude" => Command::new("claude").exec(),
        _ => Command::new("opencode").exec(),
    }
}

fn launch(shell_block: &str, window: &str) -> io::Error {
    if !online() {
        let rex = Path::new(&env::var_os("REX_BIN_DIR").unwrap_or_default()).join("rex");
        let unzoom = Command::new(rex)
            .args(["--autostart=false", "zoom", "-s", shell_block, "-w", window, "--off"])
            .stdout(Stdio::null())
            .status();
        if !unzoom.is_ok_and(|s| s.success()) {
            eprintln!("rex-agent-tab: couldn't unzoom the shell pane");
        }
        println!("No internet connection; opening a shell.");
        return login_shell();
    }
    let agent = choose();
    let err = launch_agent(agent);
    eprintln!("rex-agent-tab: couldn't start {agent}: {err}; opening a shell.");
    login_shell()
}

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    let err = match args.as_slice() {
        [command, agent] if command == "agent" => launch_agent(agent),
        [shell_block, window] => launch(shell_block, window),
        _ => {
            eprintln!("usage: rex-agent-tab SHELL_BLOCK WINDOW\n       rex-agent-tab agent NAME");
            exit(2);
        }
    };
    eprintln!("rex-agent-tab: {err}");
    exit(127);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reset_times() {
        assert_eq!(future(&Value::Null), Some(true));
        assert_eq!(future(&json!("2999-01-01T00:00:00Z")), Some(true));
        assert_eq!(future(&json!("2999-01-01T00:00:00.123+02:00")), Some(true));
        assert_eq!(future(&json!("2000-01-01T00:00:00Z")), Some(false));
        assert_eq!(future(&json!("2999-01-01")), None);
    }

    #[test]
    fn claude() {
        let event = |percent: i64, family: &str| json!({"usage_report": {"rate_limits": {"limits": [
            {"percent": percent, "resets_at": "2999-01-01T00:00:00Z",
             "scope": {"model": {"display_name": family}, "surface": {"display_name": "Claude Code"}}}]}}});
        let init = json!({"subtype": "init", "model": "claude-opus-4.5"});
        assert_eq!(claude_exhausted(&[init.clone(), event(100, "Opus 4.5")]), Some(true));
        assert_eq!(claude_exhausted(&[init.clone(), event(100, "Sonnet 4.5")]), Some(false));
        assert_eq!(claude_exhausted(&[init.clone(), event(100, "")]), Some(true));
        assert_eq!(claude_exhausted(&[init, event(99, "")]), Some(false));
    }

    #[test]
    fn codex() {
        assert_eq!(codex_exhausted(&json!({"ordinaryUsageAllowed": false})), Some(true));
        let window = |used: i64| json!({"rateLimits": {"primary": {"usedPercent": used, "resetsAt": 32_503_680_000_i64}}});
        assert_eq!(codex_exhausted(&window(100)), Some(true));
        assert_eq!(codex_exhausted(&window(50)), Some(false));
        assert_eq!(codex_exhausted(&json!({})), Some(false));
    }

    #[test]
    fn agy() {
        let group = |fraction: f64| json!({"buckets": [{"remaining_fraction": fraction}]});
        let events = |groups: Vec<Value>| vec![json!({"command": {"data": {"groups": groups}}})];
        assert_eq!(agy_exhausted(&events(vec![group(0.0), group(0.0)])), Some(true));
        assert_eq!(agy_exhausted(&events(vec![group(0.0), group(0.5)])), Some(false));
        assert_eq!(agy_exhausted(&events(vec![])), Some(false));
    }
}
