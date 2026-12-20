import os
import re
import sys
import tomllib

TARGETS = (
    ("aarch64-apple-darwin", "tgz", ("tar.gz", "tgz"), "flygraph"),
    ("x86_64-apple-darwin", "tgz", ("tar.gz", "tgz"), "flygraph"),
    ("x86_64-unknown-linux-gnu", "tgz", ("tar.gz", "tgz"), "flygraph"),
    ("aarch64-unknown-linux-gnu", "tgz", ("tar.gz", "tgz"), "flygraph"),
    ("x86_64-unknown-linux-musl", "tgz", ("tar.gz", "tgz"), "flygraph"),
    ("x86_64-pc-windows-msvc", "zip", ("zip",), "flygraph.exe"),
)

FMT_SUFFIXES = {
    "tgz": (".tgz", ".tar.gz"),
    "zip": (".zip",),
    "tar": (".tar",),
    "tbz2": (".tbz2", ".tar.bz2", ".tbz", ".tar.bz"),
    "txz": (".txz", ".tar.xz"),
    "tzstd": (".tzstd", ".tzst", ".tar.zst"),
}

TARGET_CFG = {
    "aarch64-apple-darwin": {
        "target_os": "macos",
        "target_arch": "aarch64",
        "target_env": "",
        "target_vendor": "apple",
        "target_family": "unix",
        "unix": True,
        "windows": False,
    },
    "x86_64-apple-darwin": {
        "target_os": "macos",
        "target_arch": "x86_64",
        "target_env": "",
        "target_vendor": "apple",
        "target_family": "unix",
        "unix": True,
        "windows": False,
    },
    "x86_64-unknown-linux-gnu": {
        "target_os": "linux",
        "target_arch": "x86_64",
        "target_env": "gnu",
        "target_vendor": "unknown",
        "target_family": "unix",
        "unix": True,
        "windows": False,
    },
    "aarch64-unknown-linux-gnu": {
        "target_os": "linux",
        "target_arch": "aarch64",
        "target_env": "gnu",
        "target_vendor": "unknown",
        "target_family": "unix",
        "unix": True,
        "windows": False,
    },
    "x86_64-unknown-linux-musl": {
        "target_os": "linux",
        "target_arch": "x86_64",
        "target_env": "musl",
        "target_vendor": "unknown",
        "target_family": "unix",
        "unix": True,
        "windows": False,
    },
    "x86_64-pc-windows-msvc": {
        "target_os": "windows",
        "target_arch": "x86_64",
        "target_env": "msvc",
        "target_vendor": "pc",
        "target_family": "windows",
        "unix": False,
        "windows": True,
    },
}

TEMPLATE_RE = re.compile(r"\{\s*([A-Za-z0-9_-]+)\s*\}")
ARCHIVE_KEYS = ("format", "archive-format", "archive-suffix")


def fail(message):
    sys.stderr.write(message + "\n")
    raise SystemExit(1)


def repo_root():
    here = os.path.dirname(os.path.abspath(__file__))
    return os.path.dirname(here)


def load_manifest(path):
    try:
        with open(path, "rb") as fh:
            return tomllib.load(fh)
    except FileNotFoundError:
        fail("missing Cargo.toml")
    except tomllib.TOMLDecodeError as err:
        fail("invalid Cargo.toml: " + str(err))


def target_fields(target):
    fields = TARGET_CFG.get(target)
    if fields is None:
        fail("unsupported target " + target)
    return fields


def skip_ws(text, i):
    n = len(text)
    while i < n and text[i] in " \t":
        i += 1
    return i


def parse_cfg_string(text, i):
    if i >= len(text) or text[i] != '"':
        fail("invalid cfg expression: " + text)
    i += 1
    start = i
    while i < len(text) and text[i] != '"':
        i += 1
    if i >= len(text):
        fail("invalid cfg expression: " + text)
    return text[start:i], i + 1


def parse_cfg_ident(text, i):
    start = i
    while i < len(text) and (text[i].isalnum() or text[i] in "_-"):
        i += 1
    if start == i:
        fail("invalid cfg expression: " + text)
    return text[start:i], i


def parse_cfg_expr(text, i):
    i = skip_ws(text, i)
    ident, i = parse_cfg_ident(text, i)
    i = skip_ws(text, i)
    if ident in ("all", "any", "not"):
        if i >= len(text) or text[i] != "(":
            fail("invalid cfg expression: " + text)
        i += 1
        args = []
        i = skip_ws(text, i)
        if i < len(text) and text[i] != ")":
            while True:
                node, i = parse_cfg_expr(text, i)
                args.append(node)
                i = skip_ws(text, i)
                if i < len(text) and text[i] == ",":
                    i += 1
                    continue
                break
        i = skip_ws(text, i)
        if i >= len(text) or text[i] != ")":
            fail("invalid cfg expression: " + text)
        return (ident, args), i + 1
    if i < len(text) and text[i] == "=":
        i = skip_ws(text, i + 1)
        value, i = parse_cfg_string(text, i)
        return ("eq", ident, value), i
    return ("flag", ident), i


def parse_cfg(text):
    raw = text.strip()
    if not raw.startswith("cfg(") or not raw.endswith(")"):
        fail("invalid cfg override: " + text)
    node, i = parse_cfg_expr(raw[4:-1], 0)
    i = skip_ws(raw[4:-1], i)
    if i != len(raw) - 5:
        fail("invalid cfg override: " + text)
    return node


def cfg_matches(node, fields):
    kind = node[0]
    if kind == "flag":
        name = node[1]
        if name in ("unix", "windows"):
            return bool(fields.get(name))
        return False
    if kind == "eq":
        return str(fields.get(node[1], "")) == node[2]
    if kind == "not":
        if len(node[1]) != 1:
            fail("invalid cfg not() expression")
        return not cfg_matches(node[1][0], fields)
    if kind == "all":
        return all(cfg_matches(child, fields) for child in node[1])
    if kind == "any":
        return any(cfg_matches(child, fields) for child in node[1])
    fail("invalid cfg expression")


def matching_overrides(overrides, target):
    fields = target_fields(target)
    exact = []
    cfgs = []
    for key, value in overrides.items():
        if not isinstance(value, dict):
            fail("override " + str(key) + " must be a table")
        if key == target:
            exact.append(value)
        elif isinstance(key, str) and key.startswith("cfg("):
            if cfg_matches(parse_cfg(key), fields):
                cfgs.append(value)
    return exact + cfgs


def merged_meta(base, overrides, target):
    merged = {
        "pkg-url": base.get("pkg-url"),
        "pkg-fmt": base.get("pkg-fmt"),
        "bin-dir": base.get("bin-dir"),
    }
    for item in matching_overrides(overrides, target):
        if "pkg-url" in item:
            merged["pkg-url"] = item.get("pkg-url")
            break
    for item in matching_overrides(overrides, target):
        if "pkg-fmt" in item:
            merged["pkg-fmt"] = item.get("pkg-fmt")
            break
    for item in matching_overrides(overrides, target):
        if "bin-dir" in item:
            merged["bin-dir"] = item.get("bin-dir")
            break
    return merged


def template_keys(template):
    return set(TEMPLATE_RE.findall(template))


def render_template(template, values):
    out = []
    i = 0
    n = len(template)
    while i < n:
        if template.startswith("{{", i):
            out.append("{")
            i += 2
            continue
        if template.startswith("}}", i):
            out.append("}")
            i += 2
            continue
        if template.startswith("\\\\", i):
            out.append("\\")
            i += 2
            continue
        if template[i] == "{":
            match = TEMPLATE_RE.match(template, i)
            if match is None:
                fail("invalid template: " + template)
            key = match.group(1)
            if key not in values or values[key] is None:
                fail("unknown template key {" + key + "} in " + template)
            out.append(values[key])
            i = match.end()
            continue
        out.append(template[i])
        i += 1
    return "".join(out)


def suffixes_for(pkg_fmt, windows):
    if pkg_fmt == "bin":
        return (".exe", "") if windows else ("",)
    found = FMT_SUFFIXES.get(pkg_fmt)
    if found is None:
        fail("unsupported pkg-fmt " + str(pkg_fmt))
    return found


def candidate_urls(pkg_url, values, pkg_fmt, windows):
    keys = template_keys(pkg_url)
    if keys.intersection(ARCHIVE_KEYS):
        rendered = []
        for suffix in suffixes_for(pkg_fmt, windows):
            local = dict(values)
            local["archive-suffix"] = suffix
            local["archive-format"] = suffix[1:] if suffix.startswith(".") else suffix
            local["format"] = local["archive-format"]
            rendered.append(render_template(pkg_url, local))
        return rendered
    return [render_template(pkg_url, values)]


def expected_urls(repo, version, target, archives):
    urls = []
    for archive in archives:
        urls.append(
            repo
            + "/releases/download/v"
            + version
            + "/flygraph-v"
            + version
            + "-"
            + target
            + "."
            + archive
        )
    return urls


def bin_dir_ok(rendered, version, target, binary):
    prefix = "flygraph-v" + version + "-" + target
    return rendered == prefix + "/" + binary or rendered == prefix or rendered == prefix + "/"


def validate_target(base, overrides, package, target, pkg_fmt, archives, binary):
    merged = merged_meta(base, overrides, target)
    pkg_url = merged.get("pkg-url")
    got_fmt = merged.get("pkg-fmt")
    bin_dir = merged.get("bin-dir")
    if not pkg_url or not got_fmt or not bin_dir:
        fail(target + " is missing pkg-url, pkg-fmt, or bin-dir")
    if got_fmt != pkg_fmt:
        fail(target + " pkg-fmt is " + str(got_fmt) + ", expected " + pkg_fmt)
    name = package.get("name")
    version = package.get("version")
    repo = package.get("repository")
    if not name or not version or not repo:
        fail("Cargo.toml is missing package name, version, or repository")
    windows = target.endswith("windows-msvc") or "windows" in target
    values = {
        "name": name,
        "version": version,
        "repo": repo,
        "target": target,
        "bin": "flygraph",
        "binary-ext": ".exe" if windows else "",
        "archive-suffix": None,
        "archive-format": None,
        "format": None,
    }
    urls = candidate_urls(pkg_url, values, got_fmt, windows)
    wanted = expected_urls(repo, version, target, archives)
    if not any(url in wanted for url in urls):
        fail(
            target
            + " pkg-url rendered to "
            + ", ".join(urls)
            + ", expected one of "
            + ", ".join(wanted)
        )
    bin_values = dict(values)
    suffixes = suffixes_for(got_fmt, windows)
    bin_values["archive-suffix"] = suffixes[0]
    bin_values["archive-format"] = suffixes[0][1:] if suffixes[0].startswith(".") else suffixes[0]
    bin_values["format"] = bin_values["binary-ext"]
    rendered_bin = render_template(bin_dir, bin_values)
    if not bin_dir_ok(rendered_bin, version, target, binary):
        fail(
            target
            + " bin-dir rendered to "
            + rendered_bin
            + ", expected flygraph-v"
            + version
            + "-"
            + target
            + "/"
            + binary
        )


def main():
    root = repo_root()
    manifest = load_manifest(os.path.join(root, "Cargo.toml"))
    package = manifest.get("package")
    if not isinstance(package, dict):
        fail("Cargo.toml is missing [package]")
    metadata = package.get("metadata")
    if not isinstance(metadata, dict) or "binstall" not in metadata:
        fail("missing [package.metadata.binstall]")
    binstall = metadata.get("binstall")
    if not isinstance(binstall, dict):
        fail("missing [package.metadata.binstall]")
    overrides = binstall.get("overrides") or {}
    if not isinstance(overrides, dict):
        fail("[package.metadata.binstall.overrides] must be a table")
    if not binstall.get("pkg-url") or not binstall.get("pkg-fmt") or not binstall.get("bin-dir"):
        fail("missing pkg-url, pkg-fmt, or bin-dir in [package.metadata.binstall]")
    for target, pkg_fmt, archives, binary in TARGETS:
        validate_target(binstall, overrides, package, target, pkg_fmt, archives, binary)
    return 0


if __name__ == "__main__":
    sys.exit(main())
