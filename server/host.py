"""Local development host. The setup code changes on each launch."""
import os
import secrets

import uvicorn

if __name__ == "__main__":
    os.umask(0o077)
    os.environ["TABFOLD_SETUP"] = secrets.token_urlsafe(32)
    print("Private simulator setup code (paste in Members & agents):", flush=True)
    print("http://127.0.0.1:8741#" + os.environ["TABFOLD_SETUP"], flush=True)
    uvicorn.run("api:app", host="127.0.0.1", port=8741, access_log=False)
