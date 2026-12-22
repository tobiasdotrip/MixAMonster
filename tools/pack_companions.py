"""Convertit les GLB Meshy centrés en données locales pour Roblox Studio."""
import base64
import json
from pathlib import Path
import struct
import subprocess

ROOT = Path(__file__).resolve().parents[1]
CLIENT = ROOT / "src/StarterPlayer/StarterPlayerScripts/Client"


def pack(path):
    data = path.read_bytes()
    end = 20 + struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:end])
    binary = data[end + 8:]

    def view(index):
        v = doc["bufferViews"][index]
        start = v.get("byteOffset", 0)
        return binary[start:start + v["byteLength"]]

    def read(index, fmt):
        a = doc["accessors"][index]
        block = view(a["bufferView"])[a.get("byteOffset", 0):]
        assert len(block) == a["count"] * struct.calcsize(fmt)
        return list(struct.iter_unpack(fmt, block))

    primitive, = doc["meshes"][0]["primitives"]
    attrs = primitive["attributes"]
    points = read(attrs["POSITION"], "<fff")
    normals = read(attrs["NORMAL"], "<fff")
    uv = read(attrs["TEXCOORD_0"], "<ff")
    idx = primitive["indices"]
    indices = read(idx, {5123: "<H", 5125: "<I"}[doc["accessors"][idx]["componentType"]])
    packed = bytearray(struct.pack("<HH", len(points), len(indices) // 3))
    for pos, normal, tex in zip(points, normals, uv, strict=True):
        packed.extend(struct.pack("<hhhbbbHH", *(round(x * 32767) for x in pos),
                                  *(round(x * 127) for x in normal),
                                  *(round(x * 65535) for x in tex)))
    for i, in indices:
        packed.extend(struct.pack("<H", i))
    texture = view(doc["images"][0]["bufferView"])
    packed.extend(subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", "pipe:0", "-vf", "scale=192:192:flags=lanczos",
        "-pix_fmt", "rgba", "-f", "rawvideo", "pipe:1"], input=texture))
    write_module(path.stem.capitalize() + "Data", packed)
    print(path.stem, len(points), len(indices) // 3)


def write_module(name, packed):
    compressed = subprocess.check_output(["zstd", "-q", "-15", f"--stream-size={len(packed)}", "-c"], input=packed)
    output = CLIENT / (name + ".luau")
    output.write_text('-- Généré par tools/pack_companions.py\nreturn "' + base64.b64encode(compressed).decode() + '"\n')


def pack_icons():
    # L’atlas 4 × 3 conserve du vert dans les ouvertures de la boucle et du cadenas.
    pixels = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(ROOT / "assets/Icons/NanoBanana3.png"),
        "-vf", "format=gbrap,geq=r='r(X,Y)':g='g(X,Y)':b='b(X,Y)':a='if(gt(g(X,Y)-max(r(X,Y),b(X,Y)),45),0,alpha(X,Y))',scale=256:192:flags=lanczos",
        "-pix_fmt", "rgba", "-f", "rawvideo", "pipe:1"])
    write_module("HudIcons", pixels)


if __name__ == "__main__":
    for path in sorted((ROOT / "assets/Meshy").glob("*.glb")):
        pack(path)
    pack_icons()
