"""Update the CN edition of New Qoder."""

from pathlib import Path

from updater.qoder import update

if __name__ == "__main__":
    update(
        Path(__file__).resolve().parent,
        "static.qoder.com.cn",
        "static.qoder.com.cn",
        "Qoder-CN",
    )
