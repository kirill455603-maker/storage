"""One-time setup on the owner's machine. Requires gh, Python 3 and JDK 17+."""
import base64
import getpass
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

REPO = "kirill455603-maker/storage"
NAME = "WAREHOUSE_SIGNING"
ALIAS = "warehouse"


def main():
    os.umask(0o077)
    result = subprocess.check_output(
        ["gh", "secret", "list", "--repo", REPO, "--json", "name"], text=True
    )
    if any(s["name"] == NAME for s in json.loads(result)):
        sys.exit("Секрет уже существует. Замена ключа отменена.")
    directory = Path.home() / ".warehouse-signing"
    directory.mkdir(mode=0o700, exist_ok=True)
    key = directory / "warehouse.p12"
    if key.is_symlink() or directory.is_symlink():
        sys.exit("Проверьте каталог ключа.")
    if not sys.stdin.isatty():
        sys.exit("Запустите из интерактивного терминала.")
    password = getpass.getpass("Пароль PKCS12 (минимум 16 латинских букв и/или цифр): ")
    if len(password) < 16 or not password.isascii() or not password.isalnum():
        sys.exit("Используйте длинный случайный пароль из менеджера паролей.")
    env = dict(os.environ, WAREHOUSE_PASS=password)
    args = ["-keystore", str(key), "-storetype", "PKCS12", "-alias", ALIAS,
            "-storepass:env", "WAREHOUSE_PASS"]
    if not key.exists():
        if password != getpass.getpass("Повторите пароль: "):
            sys.exit("Пароли не совпадают.")
        subprocess.run(["keytool", "-genkeypair", *args, "-keyalg", "RSA", "-keysize", "3072",
                        "-validity", "15000", "-dname", "CN=Warehouse Shift",
                        "-keypass:env", "WAREHOUSE_PASS"], env=env, check=True)
    cert = subprocess.check_output(["keytool", "-exportcert", *args], env=env)
    fingerprint = hashlib.sha256(cert).hexdigest()
    print("Сохраните резервную копию", key, "и отдельно пароль. SHA-256", fingerprint)
    payload = json.dumps({"p12": base64.b64encode(key.read_bytes()).decode(),
                          "password": password, "sha256": fingerprint})
    subprocess.run(["gh", "secret", "set", NAME, "--repo", REPO],
                   input=payload, text=True, check=True)
    print("Секрет установлен для", REPO)


if __name__ == "__main__":
    main()
