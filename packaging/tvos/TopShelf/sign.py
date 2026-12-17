"""Sign the nested Top Shelf extension before signing its container.
Run with the same wildcard development profile and identity as the app."""
import argparse
import pathlib
import plistlib
import shutil
import subprocess
import tempfile


def sign(app, entitlements, identity):
    app = pathlib.Path(app)
    extension = app / "PlugIns/MPGCShelf.appex"
    host = plistlib.loads((app / "Info.plist").read_bytes())["CFBundleIdentifier"]
    profile = app / "embedded.mobileprovision"
    details = plistlib.loads(subprocess.check_output(["security", "cms", "-D", "-i", profile]))
    grants = details["Entitlements"]
    prefix = details["ApplicationIdentifierPrefix"][0] + "."
    group = prefix + host + ".topshelf"
    if (grants["application-identifier"] != prefix + "*" or
            prefix + "*" not in grants["keychain-access-groups"]):
        raise ValueError("This helper requires a wildcard development profile with Keychain sharing")
    entitlements = pathlib.Path(entitlements)
    parent = plistlib.loads(entitlements.read_bytes())
    if parent["application-identifier"] != prefix + host:
        raise ValueError("Incorrect application identifier")
    for bundle in (app, extension):
        path = bundle / "Info.plist"
        info = plistlib.loads(path.read_bytes())
        if bundle == extension and info["CFBundleIdentifier"] != host + ".topshelf":
            raise ValueError("Incorrect extension identifier")
        info["MPGCShelfGroup"] = group
        path.write_bytes(plistlib.dumps(info))
    groups = parent.setdefault("keychain-access-groups", [prefix + host])
    if group not in groups:
        groups.append(group)
    entitlements.write_bytes(plistlib.dumps(parent))
    child = {"application-identifier": group, "keychain-access-groups": [group],
             "com.apple.developer.team-identifier": grants["com.apple.developer.team-identifier"],
             "get-task-allow": grants.get("get-task-allow", False)}
    shutil.copyfile(profile, extension / profile.name)
    with tempfile.TemporaryDirectory() as work:
        path = pathlib.Path(work) / "shelf.plist"
        path.write_bytes(plistlib.dumps(child))
        subprocess.run(["codesign", "-fs", identity, "--timestamp=none", "--generate-entitlement-der",
                        "--entitlements", path, extension], check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app")
    parser.add_argument("entitlements")
    parser.add_argument("identity")
    sign(**vars(parser.parse_args()))
