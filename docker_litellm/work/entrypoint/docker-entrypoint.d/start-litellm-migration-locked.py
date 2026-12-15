#!/usr/bin/env python3
"""Run LiteLLM's migration mode under one PostgreSQL advisory lock.

When executed without arguments by /opt/litellm/docker-entrypoint.sh, this script acts as the
LiteLLM bootstrap hook: it only runs when LITELLM_RUN_BOOTSTRAP_MIGRATION is enabled
and DATABASE_URL is configured. Explicit arguments are passed through to LiteLLM.

The lock connection is intentionally held while the child migration process runs.
Concurrent jobs therefore overlap as containers but cannot execute a migration concurrently. No connection string or secret is printed.
"""

import asyncio
import os
import re
import shutil
import subprocess
import sys

LOCK_ID = 548_019_700_001
DATABASE_URL_PATTERN = re.compile(r"postgres(?:ql)?://[^\s'\"`]+")


def log(message: str) -> None:
    print(message, flush=True)


def redact_migration_output(value: str) -> str:
    """Keep migration diagnostics while preventing connection strings in logs."""
    return DATABASE_URL_PATTERN.sub("postgresql://<REDACTED>", value)


def first_env(*names: str) -> str | None:
    for name in names:
        value = os.environ.get(name)
        if value:
            return value
    return None


def resolve_command(args: list[str]) -> list[str]:
    if args and not args[0].startswith("-") and shutil.which(args[0]):
        return list(args)
    for candidate in [
        first_env("[litellm] ENTRYPOINT_SCRIPT", "LITELLM_ENTRYPOINT_SCRIPT"),
        "/opt/litellm/start-litellm.sh",
        shutil.which("start-litellm.sh"),
    ]:
        if candidate and os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return ["/bin/bash", candidate, *args]
    return ["litellm", *args]


async def run_locked(args: list[str]) -> int:
    # Import lazily so non-bootstrap replicas do not initialize Prisma at startup.
    from prisma import Prisma

    db = Prisma()
    await db.connect()
    try:
        log("[litellm] MIGRATION_LOCK_WAITING")
        # Prisma cannot deserialize PostgreSQL's `void` return from pg_advisory_lock().
        # Poll the boolean try-lock instead; this keeps the same session-scoped singleton guarantee and records real wait.
        while True:
            lock_result = await db.query_raw(
                f"SELECT pg_try_advisory_lock({LOCK_ID}) AS acquired"
            )
            if lock_result[0]["acquired"]:
                break
            await asyncio.sleep(0.1)
        log("[litellm] MIGRATION_LOCK_ACQUIRED")

        hold_seconds = int(
            first_env("MIGRATION_LOCK_HOLD_SECONDS", "[litellm] MIGRATION_LOCK_HOLD_SECONDS")
            or "0"
        )
        if hold_seconds > 0:
            log("[litellm] MIGRATION_LOCK_TEST_HOLD")
            await asyncio.sleep(hold_seconds)
        log("[litellm] MIGRATION_EXECUTION_START")

        env = os.environ.copy()
        env["LITELLM_BOOTSTRAP_IN_PROGRESS"] = "1"
        env["LITELLM_DISABLE_PRISMA_SCHEMA_UPDATE"] = "false"

        completed = subprocess.run(
            resolve_command(args),
            check=False,
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            errors="replace",
        )
        if completed.stdout:
            print(redact_migration_output(completed.stdout), end="", flush=True)
        log("[litellm] MIGRATION_EXECUTION_DONE")
        return completed.returncode
    finally:
        try:
            await db.query_raw(f"SELECT pg_advisory_unlock({LOCK_ID})")
            log("[litellm] MIGRATION_LOCK_RELEASED")
        finally:
            await db.disconnect()


def main() -> int:
    if not sys.argv[1:]:
        # Invoked automatically as a startup script from /opt/litellm/docker-entrypoint.d/.
        if os.environ.get("LITELLM_BOOTSTRAP_IN_PROGRESS"):
            return 0
        if (os.environ.get("LITELLM_RUN_BOOTSTRAP_MIGRATION", "false").strip().lower()
                not in ("true", "1", "yes")):
            return 0
        if not os.environ.get("DATABASE_URL"):
            log("[bootstrap] DATABASE_URL not configured; skipping bootstrap migration.")
            return 0
        log("[bootstrap] LiteLLM bootstrap migration starting...")
        returncode = asyncio.run(
            run_locked(["--skip_server_startup", "--enforce_prisma_migration_check"])
        )
        if returncode != 0:
            return returncode
        log("[bootstrap] LiteLLM bootstrap migration completed successfully.")
        return 0
    return asyncio.run(run_locked(sys.argv[1:]))


if __name__ == "__main__":
    raise SystemExit(main())
