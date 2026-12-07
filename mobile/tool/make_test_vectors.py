"""Reference values from the Python engine, for the Dart engine's tests.

Run from the repository root:   python mobile/tool/make_test_vectors.py

Writes mobile/test/fixtures/:
  vectors.json        keystream, scrypt, randbelow, positions, HMAC, fingerprints...
  covers/             small cover images (RGB, RGBA, palette)
  py_hidden/          a file hidden by the Python engine (nonce in the metadata)
  py_hidden_nonce/    the same without the nonce in the metadata (nonce in vectors.json)
"""
import json
import os
import random
import shutil
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, ROOT)

from PIL import Image  # noqa: E402

import fog.fastfog as ff  # noqa: E402

OUT = os.path.join(ROOT, "mobile", "test", "fixtures")
KEY = bytes(range(32))
NONCE = bytes(range(100, 124))
PASSPHRASE = "clé de test – Fog"
SECRET_NAME = "secret message.txt"
SECRET = ("Bonjour depuis le moteur Python de Fog ! Accents : éàüß, emoji 🌫️.\n" * 4).encode("utf-8")


def noise_image(mode, size, seed):
    rnd = random.Random(seed)
    w, h = size
    if mode == "P":
        im = Image.new("P", size)
        im.putpalette([rnd.randrange(256) for _ in range(256 * 3)])
        im.putdata([rnd.randrange(256) for _ in range(w * h)])
        return im
    bands = len(mode)
    data = bytes(rnd.randrange(256) for _ in range(w * h * bands))
    return Image.frombytes(mode, size, data)


def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    covers = os.path.join(OUT, "covers")
    os.makedirs(covers)
    noise_image("RGB", (60, 40), 1).save(os.path.join(covers, "rgb.png"))
    noise_image("RGBA", (48, 48), 2).save(os.path.join(covers, "rgba.png"))
    noise_image("P", (40, 30), 3).save(os.path.join(covers, "palette.png"))
    noise_image("RGB", (50, 50), 4).save(os.path.join(covers, "photo.jpg"), quality=92)

    v = {}
    # XChaCha20 keystream (pycryptodome, 24-byte nonce)
    from Crypto.Cipher import ChaCha20
    v["xchacha20"] = {"key": KEY.hex(), "nonce": NONCE.hex(),
                      "stream": ChaCha20.new(key=KEY, nonce=NONCE).encrypt(bytes(300)).hex()}
    # scrypt
    ck, mk = ff.derive_keys(PASSPHRASE, NONCE)
    v["scrypt"] = {"passphrase": PASSPHRASE, "nonce": NONCE.hex(), "cipher_key": ck.hex(), "mac_key": mk.hex()}
    # randbelow and positions
    ks = ff.Keystream(KEY, NONCE)
    ns = [1, 2, 3, 7, 10, 255, 256, 1000, 65537, 123456789, 2 ** 40 + 7]
    v["randbelow"] = {"ns": ns, "values": [ks.randbelow(n) for n in ns for _ in range(3)]}
    pos = ff.position_stream(ff.Keystream(KEY, NONCE), 1000)
    v["positions"] = {"total": 1000, "first": [next(pos) for _ in range(60)]}
    # HMAC
    v["mac"] = {"key": mk.hex(), "flag": 1, "ext": "tar.gz".encode().hex(), "name": "archive".encode().hex(),
                "data": SECRET[:50].hex(),
                "tag": ff._mac(mk, 1, b"tar.gz", b"archive", SECRET[:50]).hex()}
    # fingerprints of the covers (normalized like the engine)
    v["fingerprints"] = {}
    for name in ("rgb.png", "rgba.png", "palette.png"):
        im = ff._normalize(Image.open(os.path.join(covers, name)))
        v["fingerprints"][name] = {"mode": im.mode, "sha256": ff._fingerprint(im).hex()}
    # required_bits
    tmp = os.path.join(OUT, "_tmp")
    os.makedirs(tmp)
    v["required_bits"] = []
    for fname, size in (("a.txt", 5), ("noext", 1000), ("arch.tar.gz", 12345), ("é long name.jpeg", 99), (".bashrc", 7)):
        p = os.path.join(tmp, fname)
        with open(p, "wb") as fh:
            fh.write(b"x" * size)
        v["required_bits"].append({"name": fname, "size": size, "bits": ff.required_bits(p)})
    # a file hidden by the Python engine
    msg = os.path.join(tmp, SECRET_NAME)
    with open(msg, "wb") as fh:
        fh.write(SECRET)
    sources = [os.path.join(covers, n) for n in ("rgb.png", "rgba.png", "palette.png")]
    ff.fog(PASSPHRASE, msg, sources, os.path.join(OUT, "py_hidden"))
    _, nonce = ff.fog(PASSPHRASE, msg, sources, os.path.join(OUT, "py_hidden_nonce"), store_nonce=False)
    v["hidden"] = {"passphrase": PASSPHRASE, "file_name": SECRET_NAME, "data": SECRET.hex(),
                   "nonce_of_py_hidden_nonce": nonce}
    shutil.rmtree(tmp)

    with open(os.path.join(OUT, "vectors.json"), "w", encoding="utf-8") as fh:
        json.dump(v, fh, indent=1, ensure_ascii=False)
    print("written to", OUT)


if __name__ == "__main__":
    main()
