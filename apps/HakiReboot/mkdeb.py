#!/usr/bin/env python3
"""mkdeb.py APP OUT.deb VERSION: HakiReboot.app as a rootless package (/var/jb/Applications), for dpkg on HakiOS.

The way the TrollStore Persistence Helper went on this phone (userland/rc.jobs.jbreg: dpkg -i, then uicache -p): a
second way in when TrollStore cannot install it. Made with the standard library only (no dpkg-deb on a Mac): a .deb is
an ar archive of debian-binary, control.tar.gz and data.tar.gz; everything in it is root's.
"""
import io
import os
import sys
import tarfile
import time

PACKAGE = "com.hakios.reboot"
PREFIX = "var/jb/Applications/HakiReboot.app"

POSTINST = """#!/var/jb/bin/sh
# registered with LaunchServices, as rc.jobs.jbreg does the Persistence Helper's
[ -x /var/jb/usr/bin/uicache ] && /var/jb/usr/bin/uicache -p /var/jb/Applications/HakiReboot.app
exit 0
"""

PRERM = """#!/var/jb/bin/sh
[ -x /var/jb/usr/bin/uicache ] && /var/jb/usr/bin/uicache -u /var/jb/Applications/HakiReboot.app
exit 0
"""


def info(name, size, mode, kind=tarfile.REGTYPE, mtime=None):
    t = tarfile.TarInfo(name)
    t.size, t.mode, t.type = size, mode, kind
    t.uid = t.gid = 0
    t.uname, t.gname = "root", "wheel"
    t.mtime = mtime if mtime is not None else int(time.time())
    return t


def tar_gz(members):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz", format=tarfile.GNU_FORMAT) as tar:
        for t, data in members:
            tar.addfile(t, io.BytesIO(data) if data is not None else None)
    return buf.getvalue()


def data_members(app):
    out, seen = [], set()
    parts = PREFIX.split("/")
    for i in range(1, len(parts)):              # ./var, ./var/jb, ./var/jb/Applications
        d = "./" + "/".join(parts[:i])
        out.append((info(d, 0, 0o755, tarfile.DIRTYPE), None))
    for root, dirs, files in os.walk(app):
        dirs.sort()
        rel = os.path.relpath(root, app)
        here = "./" + PREFIX + ("" if rel == "." else "/" + rel)
        if here not in seen:
            seen.add(here)
            out.append((info(here, 0, 0o755, tarfile.DIRTYPE), None))
        for f in sorted(files):
            path = os.path.join(root, f)
            data = open(path, "rb").read()
            mode = 0o755 if os.access(path, os.X_OK) else 0o644
            out.append((info(here + "/" + f, len(data), mode), data))
    return out


def ar(members):
    out = [b"!<arch>\n"]
    for name, data in members:
        header = f"{name:<16}{int(time.time()):<12}{0:<6}{0:<6}{0o100644:<8o}{len(data):<10}`\n".encode()
        assert len(header) == 60, name
        out += [header, data, b"\n" if len(data) % 2 else b""]
    return b"".join(out)


def main():
    if len(sys.argv) != 4:
        sys.exit("usage: mkdeb.py APP OUT.deb VERSION")
    app, deb, version = sys.argv[1:]
    data = tar_gz(data_members(app))
    installed_kb = sum(len(d) for _, d in data_members(app) if d is not None) // 1024 + 1
    control = (f"Package: {PACKAGE}\nName: HakiReboot\nVersion: {version}\nArchitecture: iphoneos-arm64\n"
               f"Section: Utilities\nMaintainer: HakiOS\nAuthor: HakiOS\nInstalled-Size: {installed_kb}\n"
               "Description: Restart HakiOS into iOS, into ABL's fastboot, or power it off (OnePlus 6T)\n").encode()
    ctl = tar_gz([(info("./", 0, 0o755, tarfile.DIRTYPE), None),
                  (info("./control", len(control), 0o644), control),
                  (info("./postinst", len(POSTINST), 0o755), POSTINST.encode()),
                  (info("./prerm", len(PRERM), 0o755), PRERM.encode())])
    with open(deb, "wb") as f:
        f.write(ar([("debian-binary", b"2.0\n"), ("control.tar.gz", ctl), ("data.tar.gz", data)]))


if __name__ == "__main__":
    main()
