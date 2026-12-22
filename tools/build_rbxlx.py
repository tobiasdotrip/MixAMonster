#!/usr/bin/env python3
"""
Générateur déterministe de place Roblox XML (.rbxlx) à partir de `src/`.
Permet d'ouvrir directement MixAMonster dans Roblox Studio sans Rojo,
en complément de la synchronisation directe MCP / Rojo (`default.project.json`).
"""

from __future__ import annotations

import argparse
import os
from pathlib import Path
from xml.sax.saxutils import escape


ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"


def cdata(text: str) -> str:
    # Découpe sécurisée si le code contient "]]>"
    safe = text.replace("]]>", "]]]]><![CDATA[>")
    return f"<![CDATA[{safe}]]>"


def script_class_and_name(file_path: Path) -> tuple[str, str]:
    name = file_path.name
    if name.endswith(".server.luau"):
        return "Script", name[: -len(".server.luau")]
    if name.endswith(".client.luau"):
        return "LocalScript", name[: -len(".client.luau")]
    if name.endswith(".luau"):
        return "ModuleScript", name[: -len(".luau")]
    raise ValueError(f"Unsupported Luau file extension: {file_path}")


def render_script_item(file_path: Path, indent: int) -> str:
    cls, inst_name = script_class_and_name(file_path)
    source = file_path.read_text(encoding="utf-8")
    pad = "  " * indent
    return (
        f'{pad}<Item class="{cls}">\n'
        f"{pad}  <Properties>\n"
        f'{pad}    <string name="Name">{escape(inst_name)}</string>\n'
        f'{pad}    <ProtectedString name="Source">{cdata(source)}</ProtectedString>\n'
        f"{pad}  </Properties>\n"
        f"{pad}</Item>\n"
    )


def render_folder_from_dir(dir_path: Path, folder_name: str, indent: int) -> str:
    pad = "  " * indent
    out = [
        f'{pad}<Item class="Folder">\n',
        f"{pad}  <Properties>\n",
        f'{pad}    <string name="Name">{escape(folder_name)}</string>\n',
        f"{pad}  </Properties>\n",
    ]
    if dir_path.exists():
        for entry in sorted(dir_path.iterdir()):
            if entry.is_dir():
                out.append(render_folder_from_dir(entry, entry.name, indent + 1))
            elif entry.is_file() and entry.suffix == ".luau":
                out.append(render_script_item(entry, indent + 1))
    out.append(f"{pad}</Item>\n")
    return "".join(out)


def build_rbxlx(output_path: Path, include_tests: bool = False) -> None:
    shared_xml = render_folder_from_dir(SRC / "ReplicatedStorage" / "Shared", "Shared", 2)
    server_xml = render_folder_from_dir(SRC / "ServerScriptService" / "Server", "Server", 2)
    client_xml = render_folder_from_dir(
        SRC / "StarterPlayer" / "StarterPlayerScripts" / "Client", "Client", 3
    )

    tests_xml = ""
    if include_tests:
        test_file = ROOT / "tests" / "StudioAcceptanceTests.server.luau"
        if test_file.exists():
            tests_xml = render_script_item(test_file, 2)

    xml = f"""<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">
  <External>null</External>
  <External>nil</External>
  <Item class="Workspace">
    <Properties>
      <string name="Name">Workspace</string>
      <bool name="FilteringEnabled">true</bool>
    </Properties>
  </Item>
  <Item class="Lighting">
    <Properties>
      <string name="Name">Lighting</string>
      <float name="Brightness">2.2</float>
      <float name="ClockTime">13.5</float>
      <bool name="GlobalShadows">true</bool>
    </Properties>
  </Item>
  <Item class="ReplicatedStorage">
    <Properties>
      <string name="Name">ReplicatedStorage</string>
    </Properties>
{shared_xml}  </Item>
  <Item class="ServerScriptService">
    <Properties>
      <string name="Name">ServerScriptService</string>
    </Properties>
{server_xml}{tests_xml}  </Item>
  <Item class="StarterPlayer">
    <Properties>
      <string name="Name">StarterPlayer</string>
    </Properties>
    <Item class="StarterPlayerScripts">
      <Properties>
        <string name="Name">StarterPlayerScripts</string>
      </Properties>
{client_xml}    </Item>
  </Item>
</roblox>
"""
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(xml, encoding="utf-8")
    print(f"Generated {output_path} ({len(xml)} bytes, include_tests={include_tests})")


def main() -> None:
    parser = argparse.ArgumentParser(description="Build MixAMonster .rbxlx from src/")
    parser.add_argument(
        "--output",
        default=str(ROOT / "build" / "MixAMonster.rbxlx"),
        help="Output .rbxlx path",
    )
    parser.add_argument(
        "--include-tests",
        action="store_true",
        help="Include isolated tests/StudioAcceptanceTests.server.luau (NEVER for release)",
    )
    args = parser.parse_args()
    build_rbxlx(Path(args.output), include_tests=args.include_tests)


if __name__ == "__main__":
    main()
