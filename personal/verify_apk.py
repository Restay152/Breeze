"""发布前验证 APK 的身份、分享入口、ABI 及固定个人签名。"""
import os
from pathlib import Path
import re
import subprocess
import sys
import zipfile


def verify(apk):
    sdk = Path(os.environ.get("ANDROID_HOME") or os.environ["ANDROID_SDK_ROOT"])
    tools = sdk / "build-tools" / "37.0.0"
    suffix = ".exe" if os.name == "nt" else ""
    aapt = tools / ("aapt" + suffix)
    signer = tools / ("apksigner.bat" if os.name == "nt" else "apksigner")

    def run(*args):
        return subprocess.run([str(arg) for arg in args], check=True, capture_output=True, text=True, encoding="utf-8").stdout

    badging = run(aapt, "dump", "badging", apk)
    if "package: name='com.zephyr.breeze.soutu'" not in badging:
        raise RuntimeError("APK 包名不属于个人版")
    if "application-label:'Breeze 搜图个人版'" not in badging:
        raise RuntimeError("APK 应用名称错误")
    manifest = run(aapt, "dump", "xmltree", apk, "AndroidManifest.xml")
    for value in ("android.intent.action.SEND", "android.intent.action.SEND_MULTIPLE", "image/*"):
        if value not in manifest:
            raise RuntimeError("缺少图片分享入口：" + value)
    with zipfile.ZipFile(apk) as archive:
        abis = {name.split("/")[1] for name in archive.namelist() if name.startswith("lib/") and name.endswith(".so")}
        if abis != {"arm64-v8a"}:
            raise RuntimeError("APK ABI 不符合个人 ARM64 构建：" + str(abis))
        for name in ("lib/arm64-v8a/libflutter.so", "lib/arm64-v8a/libwaifu2x_cli.so"):
            if name not in archive.namelist():
                raise RuntimeError("缺少原生组件：" + name)
    signed = run(signer, "verify", "--print-certs", apk)
    digest = re.search(r"certificate SHA-256 digest: ([0-9a-fA-F]+)", signed)
    expected = (Path(__file__).parent / "signing-certificate.sha256").read_text().strip()
    if digest is None or digest[1].lower() != expected:
        raise RuntimeError("APK 未使用固定的个人签名")
    print("个人 APK 包名、名称、分享入口、ARM64 组件及签名验证通过")


if __name__ == "__main__":
    verify(Path(sys.argv[1]))
