import os
import re
import sys

TAG_RE = re.compile(r"^v\d+\.\d+\.\d+$")
DIGEST_RE = re.compile(r"^[0-9a-fA-F]{64}$")
HOMEBREW_TARGETS = (
    ("macos", "arm", "aarch64-apple-darwin"),
    ("macos", "intel", "x86_64-apple-darwin"),
    ("linux", "arm", "aarch64-unknown-linux-gnu"),
    ("linux", "intel", "x86_64-unknown-linux-gnu"),
)
REPO = "https://github.com/flygraph-ai/flygraph-cli"


def fail(message):
    sys.stderr.write(message + "\n")
    raise SystemExit(1)


def parse_sums(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            text = fh.read()
    except FileNotFoundError:
        fail("missing checksums file " + path)
    except OSError as err:
        fail("cannot read " + path + ": " + str(err))
    found = {}
    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) < 2:
            fail("invalid SHA256SUMS line: " + raw)
        digest = parts[0]
        name = parts[1]
        if name.startswith("*"):
            name = name[1:]
        if not DIGEST_RE.match(digest):
            fail("invalid SHA-256 digest: " + digest)
        found[name] = digest.lower()
    return found


def digest_for(found, tag, target):
    name = "flygraph-" + tag + "-" + target + ".tar.gz"
    digest = found.get(name)
    if digest is None:
        fail("SHA256SUMS.txt has no entry for " + name)
    return digest


def asset_url(tag, target):
    return REPO + "/releases/download/" + tag + "/flygraph-" + tag + "-" + target + ".tar.gz"


def render_formula(tag, found):
    lines = [
        "class Flygraph < Formula",
        '  desc "Command-line interface for flygraph-core"',
        '  homepage "https://github.com/flygraph-ai/flygraph-cli"',
        '  license "MIT"',
        "",
        "  on_macos do",
        "    on_arm do",
        '      url "' + asset_url(tag, "aarch64-apple-darwin") + '"',
        '      sha256 "' + digest_for(found, tag, "aarch64-apple-darwin") + '"',
        "    end",
        "    on_intel do",
        '      url "' + asset_url(tag, "x86_64-apple-darwin") + '"',
        '      sha256 "' + digest_for(found, tag, "x86_64-apple-darwin") + '"',
        "    end",
        "  end",
        "",
        "  on_linux do",
        "    on_arm do",
        '      url "' + asset_url(tag, "aarch64-unknown-linux-gnu") + '"',
        '      sha256 "' + digest_for(found, tag, "aarch64-unknown-linux-gnu") + '"',
        "    end",
        "    on_intel do",
        '      url "' + asset_url(tag, "x86_64-unknown-linux-gnu") + '"',
        '      sha256 "' + digest_for(found, tag, "x86_64-unknown-linux-gnu") + '"',
        "    end",
        "  end",
        "",
        "  def install",
        '    bin.install "flygraph"',
        '    doc.install "README.md"',
        '    prefix.install "LICENSE"',
        "  end",
        "",
        "  test do",
        '    assert_equal "flygraph #{version}", shell_output("#{bin}/flygraph --version").strip',
        """    assert_equal '{"path":".flygraph/flygraph.db"}', shell_output("#{bin}/flygraph init").strip""",
        '    assert_path_exists testpath/".flygraph/flygraph.db"',
        """    assert_equal '{"last_recorded_at":0}', shell_output("#{bin}/flygraph store clock").strip""",
        "  end",
        "end",
        "",
    ]
    return "\n".join(lines)


def main(argv):
    if len(argv) < 2 or len(argv) > 4:
        fail("usage: render_formula.py <tag> [sums_path] [out_path]")
    tag = argv[1]
    if not TAG_RE.match(tag):
        fail("refusing tag " + tag)
    sums_path = argv[2] if len(argv) >= 3 else "SHA256SUMS.txt"
    out_path = argv[3] if len(argv) >= 4 else os.path.join("Formula", "flygraph.rb")
    found = parse_sums(sums_path)
    for _os_name, _arch, target in HOMEBREW_TARGETS:
        digest_for(found, tag, target)
    text = render_formula(tag, found)
    parent = os.path.dirname(out_path)
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as fh:
        fh.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
