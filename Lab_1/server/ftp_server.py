import os
from pathlib import Path

from pyftpdlib.authorizers import DummyAuthorizer
from pyftpdlib.handlers import FTPHandler
from pyftpdlib.servers import FTPServer


def main():
    credentials = Path(os.environ["CREDENTIALS_DIRECTORY"]) / "ftp-password"
    password = credentials.read_text(encoding="utf-8").rstrip("\r\n")
    if not password or any(character.isspace() for character in password):
        raise SystemExit("Set a non-empty FTP password without whitespace")

    authorizer = DummyAuthorizer()
    authorizer.add_user(
        os.environ["FTP_LOGIN"],
        password,
        os.environ["STATE_DIRECTORY"],
        perm="elwfr",
    )

    handler = FTPHandler
    handler.authorizer = authorizer
    handler.passive_ports = range(30000, 30011)
    server = FTPServer(
        (os.environ["FTP_BIND_IP"], int(os.environ["FTP_PORT"])), handler
    )
    server.serve_forever()


if __name__ == "__main__":
    main()
