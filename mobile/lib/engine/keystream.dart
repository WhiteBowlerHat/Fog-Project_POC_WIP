// XChaCha20 keystream and the deterministic random generator built on it.
//
// Must match the Python engine (fog/fastfog.py) bit for bit:
//  * pycryptodome's ChaCha20 with a 24-byte nonce is XChaCha20:
//    subkey = HChaCha20(key, nonce[0:16]), then ChaCha20 (RFC 7539, 32-bit
//    block counter starting at 0) with the 12-byte nonce 00000000 || nonce[16:24].
//  * Keystream.randbelow: rejection sampling on big-endian integers of
//    (bitLength(n) + 7) ~/ 8 + 1 bytes.
//  * PositionStream: lazy, sparse partial Fisher-Yates.
import 'dart:typed_data';

const _sigma = [0x61707865, 0x3320646e, 0x79622d32, 0x6b206574]; // "expand 32-byte k"

int _rotl(int v, int c) => ((v << c) | (v >> (32 - c))) & 0xffffffff;

void _quarter(Uint32List s, int a, int b, int c, int d) {
  s[a] = (s[a] + s[b]) & 0xffffffff;
  s[d] = _rotl(s[d] ^ s[a], 16);
  s[c] = (s[c] + s[d]) & 0xffffffff;
  s[b] = _rotl(s[b] ^ s[c], 12);
  s[a] = (s[a] + s[b]) & 0xffffffff;
  s[d] = _rotl(s[d] ^ s[a], 8);
  s[c] = (s[c] + s[d]) & 0xffffffff;
  s[b] = _rotl(s[b] ^ s[c], 7);
}

void _rounds(Uint32List s) {
  for (var i = 0; i < 10; i++) {
    _quarter(s, 0, 4, 8, 12);
    _quarter(s, 1, 5, 9, 13);
    _quarter(s, 2, 6, 10, 14);
    _quarter(s, 3, 7, 11, 15);
    _quarter(s, 0, 5, 10, 15);
    _quarter(s, 1, 6, 11, 12);
    _quarter(s, 2, 7, 8, 13);
    _quarter(s, 3, 4, 9, 14);
  }
}

int _le32(List<int> b, int o) => b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

/// HChaCha20: 32-byte subkey from a 32-byte key and a 16-byte nonce.
Uint8List hchacha20(Uint8List key, Uint8List nonce16) {
  final s = Uint32List(16);
  for (var i = 0; i < 4; i++) {
    s[i] = _sigma[i];
  }
  for (var i = 0; i < 8; i++) {
    s[4 + i] = _le32(key, 4 * i);
  }
  for (var i = 0; i < 4; i++) {
    s[12 + i] = _le32(nonce16, 4 * i);
  }
  _rounds(s);
  final out = Uint8List(32);
  final words = [s[0], s[1], s[2], s[3], s[12], s[13], s[14], s[15]];
  for (var i = 0; i < 8; i++) {
    final w = words[i];
    out[4 * i] = w & 0xff;
    out[4 * i + 1] = (w >> 8) & 0xff;
    out[4 * i + 2] = (w >> 16) & 0xff;
    out[4 * i + 3] = (w >> 24) & 0xff;
  }
  return out;
}

/// XChaCha20 keystream generator (bytes produced block by block).
class XChaCha20 {
  final Uint32List _init = Uint32List(16);
  final Uint32List _work = Uint32List(16);
  final Uint8List _block = Uint8List(64);
  int _counter = 0;
  int _pos = 64;

  XChaCha20(Uint8List key, Uint8List nonce24) {
    if (key.length != 32 || nonce24.length != 24) {
      throw ArgumentError('XChaCha20 needs a 32-byte key and a 24-byte nonce');
    }
    final sub = hchacha20(key, Uint8List.sublistView(nonce24, 0, 16));
    for (var i = 0; i < 4; i++) {
      _init[i] = _sigma[i];
    }
    for (var i = 0; i < 8; i++) {
      _init[4 + i] = _le32(sub, 4 * i);
    }
    _init[13] = 0; // nonce = 00000000 || nonce24[16:24]
    _init[14] = _le32(nonce24, 16);
    _init[15] = _le32(nonce24, 20);
  }

  void _refill() {
    _init[12] = _counter & 0xffffffff;
    _counter++;
    _work.setAll(0, _init);
    _rounds(_work);
    for (var i = 0; i < 16; i++) {
      final w = (_work[i] + _init[i]) & 0xffffffff;
      _block[4 * i] = w & 0xff;
      _block[4 * i + 1] = (w >> 8) & 0xff;
      _block[4 * i + 2] = (w >> 16) & 0xff;
      _block[4 * i + 3] = (w >> 24) & 0xff;
    }
    _pos = 0;
  }

  int nextByte() {
    if (_pos == 64) _refill();
    return _block[_pos++];
  }

  Uint8List take(int n) {
    final out = Uint8List(n);
    for (var i = 0; i < n; i++) {
      out[i] = nextByte();
    }
    return out;
  }
}

/// Deterministic RNG on top of the XChaCha20 keystream.
class Keystream {
  final XChaCha20 _cipher;

  Keystream(Uint8List key, Uint8List nonce) : _cipher = XChaCha20(key, nonce);

  /// Uniform integer in [0, n) via rejection sampling (no modulo bias).
  int randbelow(int n) {
    if (n < 1) throw ArgumentError('n must be >= 1');
    final nbytes = (n.bitLength + 7) ~/ 8 + 1;
    if (nbytes > 7) throw ArgumentError('n too large');
    final range = 1 << (8 * nbytes);
    final limit = (range ~/ n) * n;
    while (true) {
      var v = 0;
      for (var i = 0; i < nbytes; i++) {
        v = (v << 8) | _cipher.nextByte();
      }
      if (v < limit) return v % n;
    }
  }
}

/// Distinct positions in [0, total) in secret random order. The j-th position
/// depends only on the key and j, never on the message length.
class PositionStream {
  final Keystream _rng;
  final int total;
  final Map<int, int> _swapped = {};
  int _j = 0;

  PositionStream(this._rng, this.total);

  int next() {
    if (_j >= total) throw StateError('no more positions');
    final j = _j;
    final r = j + _rng.randbelow(total - j);
    final vj = _swapped[j] ?? j;
    final vr = _swapped[r] ?? r;
    _swapped[r] = vj; // index j is never read again
    _swapped.remove(j);
    _j++;
    return vr;
  }
}
