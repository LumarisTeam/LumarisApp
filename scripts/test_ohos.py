#!/usr/bin/env python3
"""Build and drive native smoke tests on one connected HarmonyOS emulator."""

import argparse
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import time
from urllib.parse import urlsplit, urlunsplit


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--device", help="hdc target ID; optional with one device")
    args = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    env = os.environ.copy()
    deveco = Path(env.get("DEVECO_HOME", "/Applications/DevEco-Studio.app/Contents"))
    sdk = Path(env.setdefault("DEVECO_SDK_HOME", str(deveco / "sdk")))
    env["PATH"] = os.pathsep.join(
        str(path)
        for path in (
            deveco / "tools/node/bin",
            deveco / "tools/ohpm/bin",
            deveco / "tools/hvigor/bin",
            sdk / "default/openharmony/toolchains",
            env.get("PATH", ""),
        )
    )
    flutter = env.get("OHOS_FLUTTER_BIN", str(root / ".fvm/flutter_sdk/bin/flutter"))
    hdc = shutil.which("hdc", path=env["PATH"])
    if not hdc or not Path(flutter).is_file():
        raise RuntimeError("Install DevEco Studio and the project's FVM SDK first.")

    def run(command, *, capture=False, check=True):
        return subprocess.run(
            command, cwd=root, env=env, text=True, check=check,
            stdout=subprocess.PIPE if capture else None,
            stderr=subprocess.PIPE if capture else None,
        )

    targets = run([hdc, "list", "targets"], capture=True).stdout.splitlines()
    targets = [target.strip() for target in targets if target.strip() != "[Empty]" and target.strip()]
    device = args.device
    if device is None:
        if len(targets) != 1:
            raise RuntimeError("Connect one emulator, or select it with --device <ID>.")
        device = targets[0]
    if device not in targets:
        raise RuntimeError(f"Device is not connected: {device}")

    def on_device(*command, **kwargs):
        return run([hdc, "-t", device, *command], **kwargs)

    model = on_device("shell", "param", "get", "const.product.model", capture=True).stdout.strip()
    if "emulator" not in model.lower():
        raise RuntimeError("This unsigned test runner requires a HarmonyOS emulator.")

    overrides = root / "pubspec_overrides.yaml"
    if not overrides.exists():
        shutil.copyfile(root / "ohos/flutter_overrides.yaml", overrides)

    run([flutter, "pub", "get"])
    target = "integration_test/ohos_startup_test.dart"
    run([flutter, "build", "hap", "--debug", "--no-codesign", "--no-pub", "-t", target])
    binary = root / "ohos/entry/build/default/outputs/default/entry-default-unsigned.hap"
    bundle = "com.example.ios_club_app"
    on_device("shell", "aa", "force-stop", bundle, check=False, capture=True)
    install = on_device("install", str(binary), capture=True)
    if "install bundle successfully" not in install.stdout.lower():
        raise RuntimeError(f"Test HAP installation failed: {install.stdout} {install.stderr}")
    on_device("shell", "aa", "start", "-a", "EntryAbility", "-b", bundle)

    # This SDK cannot parse a prebuilt HAP via --use-application-binary.
    # Connect the driver to the installed test app's VM service instead.
    service_uri = None
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        pid = on_device("shell", "pidof", bundle, capture=True, check=False).stdout.strip().split()
        if pid and pid[0].isdigit():
            logs = on_device("shell", "hilog", "-x", "-P", pid[0], capture=True).stdout
            matches = re.findall(r"The Dart VM service is listening on (http://127\.0\.0\.1:\d+/\S+)", logs)
            if matches:
                service_uri = urlsplit(matches[-1])
                break
        time.sleep(0.25)
    if service_uri is None:
        raise RuntimeError("No Dart VM service appeared within 30 seconds; inspect HiLog.")

    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        host_port = probe.getsockname()[1]
    local = f"tcp:{host_port}"
    remote = f"tcp:{service_uri.port}"
    on_device("fport", local, remote, capture=True)
    try:
        forwarded_uri = urlunsplit(service_uri._replace(netloc=f"127.0.0.1:{host_port}"))
        run([
            flutter, "drive", "--no-pub", "--driver=test_driver/integration_test.dart",
            f"--target={target}", f"--use-existing-app={forwarded_uri}", "-d", device,
        ])
    finally:
        on_device("fport", "rm", local, remote, capture=True, check=False)
        on_device("shell", "aa", "force-stop", bundle, capture=True, check=False)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        print(f"OHOS integration test failed: {error}", file=sys.stderr)
        sys.exit(1)
