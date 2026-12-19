use std::io::Write;
use std::process::{Command, Stdio};

const CORE: &str = include_str!("flygraph-core.lean");
const CLI: &str = include_str!("flygraph-cli.lean");
const TRACE: &str = include_str!("flygraph-cli-trace.lean");
const CORE_SHA256: &str = "471bdc079eca9cf264dd7d2a05e02ca7f94dcaade89a0e91d52cd5b6e5691c0c";
const STANDARD_AXIOMS: [&str; 3] = ["propext", "Classical.choice", "Quot.sound"];
const FORBIDDEN: [&str; 8] = [
    "axiom",
    "sorry",
    "admit",
    "implemented_by",
    "extern",
    "partial",
    "unsafe",
    "example",
];
const MODIFIERS: [&str; 6] = [
    "private",
    "protected",
    "noncomputable",
    "scoped",
    "local",
    "public",
];

fn words(line: &str) -> impl Iterator<Item = &str> {
    line.split(|c: char| !(c.is_alphanumeric() || c == '_'))
}

fn strip_attrs(line: &str) -> &str {
    let mut rest = line.trim_start();
    while rest.starts_with("@[") {
        if let Some(end) = rest.find(']') {
            rest = rest[end + 1..].trim_start();
        } else {
            break;
        }
    }
    rest
}

fn strip_modifiers(line: &str) -> &str {
    let mut rest = strip_attrs(line);
    loop {
        let Some((word, tail)) = rest.split_once(' ') else {
            return rest;
        };
        if MODIFIERS.contains(&word) {
            rest = tail.trim_start();
        } else {
            return rest;
        }
    }
}

fn theorem_name(line: &str) -> Option<&str> {
    let line = strip_modifiers(line);
    let rest = line.strip_prefix("theorem ")?;
    let name = rest
        .trim_start()
        .split(|c: char| c.is_whitespace() || "(:{[".contains(c))
        .next()
        .unwrap_or("");
    if name.is_empty() {
        None
    } else {
        Some(name)
    }
}

fn run_lean(source: String) -> Vec<String> {
    let mut lean = Command::new("lean")
        .arg("--stdin")
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .expect("lean must be on PATH");
    let mut stdin = lean.stdin.take().expect("lean stdin");
    let writer = std::thread::spawn(move || stdin.write_all(source.as_bytes()));
    let output = lean.wait_with_output().expect("lean ran");
    writer
        .join()
        .expect("writer thread")
        .expect("lean read the source");
    let stderr = String::from_utf8_lossy(&output.stderr);
    let text = String::from_utf8(output.stdout).expect("lean printed UTF-8");
    assert!(output.status.success(), "lean failed:\n{text}\n{stderr}");
    text.lines().map(String::from).collect()
}

fn axioms_of(report: &str) -> Vec<&str> {
    match report.split_once("depends on axioms: [") {
        Some((_, list)) => list.trim_end_matches(']').split(", ").collect(),
        None => {
            assert!(
                report.ends_with("does not depend on any axioms"),
                "unexpected report: {report}"
            );
            Vec::new()
        }
    }
}

fn pinned_lean_version() -> &'static str {
    include_str!("../lean-toolchain")
        .trim()
        .rsplit_once('v')
        .expect("lean-toolchain pins a version")
        .1
}

fn lean_reports_pinned_version() {
    let output = Command::new("lean")
        .arg("--version")
        .output()
        .expect("lean must be on PATH");
    assert!(output.status.success(), "lean --version failed");
    let text = String::from_utf8(output.stdout).expect("lean --version printed UTF-8");
    let pinned = pinned_lean_version();
    assert!(
        text.contains(&format!("version {pinned}")),
        "lean --version {text:?} does not match lean-toolchain {pinned}"
    );
}

fn assert_forbidden_tokens() {
    for source in [CORE, CLI, TRACE] {
        for token in FORBIDDEN {
            assert!(
                !source.lines().flat_map(words).any(|word| word == token),
                "a Lean file uses {token}"
            );
        }
        assert!(
            !source.lines().any(|line| line.contains("@[extern")),
            "a Lean file uses @[extern]"
        );
    }
}

fn sha256_hex(data: &[u8]) -> String {
    let mut h: [u32; 8] = [
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab,
        0x5be0cd19,
    ];
    let k: [u32; 64] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4,
        0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe,
        0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f,
        0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
        0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc,
        0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
        0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116,
        0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7,
        0xc67178f2,
    ];
    let bit_len = (data.len() as u64) * 8;
    let mut msg = data.to_vec();
    msg.push(0x80);
    while msg.len() % 64 != 56 {
        msg.push(0);
    }
    msg.extend_from_slice(&bit_len.to_be_bytes());
    for chunk in msg.chunks_exact(64) {
        let mut w = [0u32; 64];
        for i in 0..16 {
            w[i] = u32::from_be_bytes(chunk[i * 4..i * 4 + 4].try_into().unwrap());
        }
        for i in 16..64 {
            let s0 = w[i - 15].rotate_right(7) ^ w[i - 15].rotate_right(18) ^ (w[i - 15] >> 3);
            let s1 = w[i - 2].rotate_right(17) ^ w[i - 2].rotate_right(19) ^ (w[i - 2] >> 10);
            w[i] = w[i - 16]
                .wrapping_add(s0)
                .wrapping_add(w[i - 7])
                .wrapping_add(s1);
        }
        let mut a = h[0];
        let mut b = h[1];
        let mut c = h[2];
        let mut d = h[3];
        let mut e = h[4];
        let mut f = h[5];
        let mut g = h[6];
        let mut hh = h[7];
        for i in 0..64 {
            let s1 = e.rotate_right(6) ^ e.rotate_right(11) ^ e.rotate_right(25);
            let ch = (e & f) ^ ((!e) & g);
            let t1 = hh
                .wrapping_add(s1)
                .wrapping_add(ch)
                .wrapping_add(k[i])
                .wrapping_add(w[i]);
            let s0 = a.rotate_right(2) ^ a.rotate_right(13) ^ a.rotate_right(22);
            let maj = (a & b) ^ (a & c) ^ (b & c);
            let t2 = s0.wrapping_add(maj);
            hh = g;
            g = f;
            f = e;
            e = d.wrapping_add(t1);
            d = c;
            c = b;
            b = a;
            a = t1.wrapping_add(t2);
        }
        h[0] = h[0].wrapping_add(a);
        h[1] = h[1].wrapping_add(b);
        h[2] = h[2].wrapping_add(c);
        h[3] = h[3].wrapping_add(d);
        h[4] = h[4].wrapping_add(e);
        h[5] = h[5].wrapping_add(f);
        h[6] = h[6].wrapping_add(g);
        h[7] = h[7].wrapping_add(hh);
    }
    h.iter().map(|x| format!("{x:08x}")).collect()
}

fn assert_core_hash() {
    let digest = sha256_hex(CORE.as_bytes());
    assert_eq!(
        digest, CORE_SHA256,
        "vendored flygraph-core.lean hash mismatch"
    );
}

fn assert_standard_axioms() {
    let core_theorems: Vec<&str> = CORE.lines().filter_map(theorem_name).collect();
    let cli_theorems: Vec<&str> = CLI.lines().filter_map(theorem_name).collect();
    assert!(!core_theorems.is_empty(), "no core theorems found");
    assert!(!cli_theorems.is_empty(), "no cli theorems found");
    let mut source = String::from(CORE);
    source.push('\n');
    source.push_str(CLI);
    source.push('\n');
    source.push_str(TRACE);
    source.push_str("\nnamespace GraphStoreSpec\n");
    for name in &core_theorems {
        source.push_str(&format!("#print axioms {name}\n"));
    }
    source.push_str("end GraphStoreSpec\nnamespace FlygraphCliSpec\n");
    for name in &cli_theorems {
        source.push_str(&format!("#print axioms {name}\n"));
    }
    source.push_str("end FlygraphCliSpec\n");
    let reports = run_lean(source);
    assert_eq!(
        reports.len(),
        core_theorems.len() + cli_theorems.len(),
        "{reports:#?}"
    );
    for report in &reports {
        for axiom in axioms_of(report) {
            assert!(STANDARD_AXIOMS.contains(&axiom), "{report}");
        }
    }
}

#[test]
fn lean_files_use_only_standard_axioms() {
    lean_reports_pinned_version();
    assert_forbidden_tokens();
    assert_core_hash();
    assert_standard_axioms();
}

#[test]
fn lean_concat_compiles() {
    let mut source = String::from(CORE);
    source.push('\n');
    source.push_str(CLI);
    source.push('\n');
    source.push_str(TRACE);
    let reports = run_lean(source);
    assert!(reports.is_empty(), "{reports:#?}");
}
