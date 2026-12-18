"""Acrescenta à parte Android gerada pelo `flutter create` o que o Flutter
não gera sozinho: a tela de medição em realidade aumentada (ARCore,
opcional) e o canal que o app usa para abri-la.

Roda no GitHub Actions, depois do `flutter create`. Pode rodar de novo
sem duplicar nada.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ANDROID = ROOT / "android" / "app"
EXTRA = ROOT / "android_extra"
ARCORE = "com.google.ar:core:1.50.0"


def main() -> None:
    # 1) Código Kotlin: MainActivity (com o canal) e a tela de RA, no mesmo
    #    pacote do MainActivity gerado.
    mains = list((ANDROID / "src" / "main").rglob("MainActivity.kt"))
    if not mains:
        sys.exit("MainActivity.kt não encontrado")
    main_kt = mains[0]
    pkg = re.search(r"^package\s+([\w.]+)", main_kt.read_text(), re.M).group(1)
    for name in ("MainActivity.kt", "ArMeasureActivity.kt"):
        src = (EXTRA / "kotlin" / name).read_text().replace("__PKG__", pkg)
        (main_kt.parent / name).write_text(src)
    print(f"Kotlin copiado para {main_kt.parent} (pacote {pkg})")

    # 2) Manifesto: câmera, RA opcional e a tela de medição.
    manifest = ANDROID / "src" / "main" / "AndroidManifest.xml"
    m = manifest.read_text()
    if "android.permission.CAMERA" not in m:
        m = m.replace(
            "<application",
            '<uses-permission android:name="android.permission.CAMERA" />\n'
            '    <uses-feature android:name="android.hardware.camera.ar" android:required="false" />\n'
            '    <uses-feature android:name="android.hardware.camera" android:required="false" />\n'
            "    <application",
            1,
        )
    if "com.google.ar.core" not in m:
        m = m.replace(
            "</application>",
            '    <meta-data android:name="com.google.ar.core" android:value="optional" />\n'
            '        <activity\n'
            '            android:name=".ArMeasureActivity"\n'
            '            android:exported="false"\n'
            '            android:screenOrientation="portrait"\n'
            '            android:configChanges="orientation|screenSize"\n'
            '            android:theme="@android:style/Theme.Black.NoTitleBar.Fullscreen" />\n'
            "    </application>",
            1,
        )
    manifest.write_text(m)
    print("Manifesto atualizado")

    # 3) Gradle: biblioteca do ARCore e Android 7.0 (API 24) no mínimo.
    gradle = ANDROID / "build.gradle.kts"
    g = gradle.read_text()
    if ARCORE not in g:
        g += (
            "\n// Medir com a câmera em realidade aumentada (ARCore opcional).\n"
            f'dependencies {{\n    implementation("{ARCORE}")\n}}\n'
            "android {\n    defaultConfig {\n        minSdk = maxOf(minSdk ?: 24, 24)\n    }\n}\n"
        )
    gradle.write_text(g)
    print("Gradle atualizado")


if __name__ == "__main__":
    main()
