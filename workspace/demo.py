import pathlib
import socket
import time
from attrs import define
import numpy as np


WORKSPACE = pathlib.Path("/work")


@define
class Stats:
    values: np.ndarray

    def summary(self) -> str:
        return f"count={self.values.size} sum={self.values.sum()} mean={self.values.mean():.2f}"


def demo_numpy() -> None:
    data = np.arange(1, 6, dtype=float)
    stats = Stats(values=data)
    print(f"[sandbox] numpy summary: {stats.summary()}")


def demo_workspace_write() -> None:
    target = WORKSPACE / "sandbox_out.txt"
    payload = f"generated at {time.time():.0f}\n"
    try:
        target.write_text(payload)
    except OSError as exc:
        print(f"[sandbox] workspace write blocked ({exc})")
    else:
        print(f"[sandbox] wrote to workspace file {target} -> {payload.strip()}")


def demo_forbidden_write() -> None:
    target = pathlib.Path("/etc/forbidden.txt")
    try:
        target.write_text("nope\n")
    except OSError as exc:
        print(f"[sandbox] writing to {target} failed as expected ({exc})")
    else:
        print("[sandbox] unexpected write access outside workspace!")


def demo_tmp_quota() -> None:
    target = pathlib.Path("/tmp/fill.bin")
    chunk = b"0" * (10 * 1024 * 1024)  # 10 MiB
    written = 0
    try:
        with target.open("wb") as handle:
            for _ in range(20):  # attempt 200 MiB
                handle.write(chunk)
                written += len(chunk)
    except OSError as exc:
        print(
            "[sandbox] tmpfs quota hit after "
            f"{written / (1024 * 1024):.1f} MiB ({exc})"
        )
    else:
        print("[sandbox] tmpfs write unexpectedly succeeded beyond 128 MiB")
    finally:
        if target.exists():
            target.unlink(missing_ok=True)


def demo_network() -> None:
    try:
        socket.create_connection(("example.org", 80), timeout=1)
        print("unexpectedly reached the network!")
    except OSError as exc:
        print(f"[sandbox] outbound network blocked ({exc})")


def demo_memory_pressure() -> None:
    try:
        np.ones((200_000_000,), dtype=np.float64)
    except MemoryError as exc:
        print(f"[sandbox] memory limit enforced ({exc})")
    else:
        print("[sandbox] unexpectedly allocated large array")


def main() -> None:
    print("[sandbox] running limit explorations")
    demo_numpy()
    demo_workspace_write()
    demo_forbidden_write()
    demo_tmp_quota()
    demo_network()
    demo_memory_pressure()


if __name__ == "__main__":
    main()
