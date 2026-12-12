"""Run the IconMaker pixel-size converter from its original command path."""

from pathlib import Path
from runpy import run_path


if __name__ == "__main__":
    tools = Path(__file__).resolve().parent
    run_path(str(tools / "IconMaker" / "src" / "tool_pixel" / "pixelize-icons.py"), run_name="__main__")
