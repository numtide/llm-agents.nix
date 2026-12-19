"""Update the international edition of New Qoder."""

from pathlib import Path

from updater.qoder import update

if __name__ == "__main__":
    update(
        Path(__file__).resolve().parent,
        "download.qoder.com",
        "download.qoder.com.cn",
        "Qoder",
    )
