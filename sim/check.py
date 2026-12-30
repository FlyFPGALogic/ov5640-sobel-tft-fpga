"""Compare the actual TFT stream with a full-image integer model."""
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
H, W = 272, 480


def load(path):
    # readmemh and simulator dumps both use four hex digits per pixel
    return np.frombuffer(bytes.fromhex(path.read_text()), dtype=">u2").astype(np.int32).reshape(H, W)


def components(p):
    r, g, b = p >> 11, p >> 5 & 63, p & 31
    return r * 8 + (r >> 2), g * 4 + (g >> 4), b * 8 + (b >> 2)


def pack(r, g, b):
    return (r << 11) | (g << 5) | b


raw = load(ROOT / "sim/board.hex")
r, g, b = components(raw)
l = (2*r + 5*g + b) // 8
# Independent reference: convolve each full frame using the two Sobel kernels.
k = np.array([[-1, 0, 1], [-2, 0, 2], [-1, 0, 1]])
windows = np.lib.stride_tricks.sliding_window_view(l, (3, 3))
mag = np.zeros_like(l)
for kernel in (k, k.T):
    mag[1:-1, 1:-1] += np.abs(np.einsum("ijkl,kl->ij", windows, kernel))
y, x = np.indices(l.shape)


def render(frame, mode, threshold, split):
    edge = mag >= threshold
    if mode == 0:
        p = raw
    elif mode == 1:
        p = edge * 65535
    elif mode == 2:
        wave = (x//2 + y + frame + 1) % 256
        hue = np.minimum(wave, 255-wave)//4
        core = pack(hue, 63-2*hue, 31)
        glow = pack(hue//2, 15-hue//2, 27)
        v = l//16
        base = pack(v, v, 5+v)
        base = np.where(y%4 == 3, (base//2) & 0x7bef, base)
        p = np.where(edge, core, np.where(mag >= threshold//2, glow, base))
    elif mode == 3:
        t = (l % 64)//2
        p = np.choose(l//64, [
            pack(t//2, 0, 6+t//2),
            pack(16+t//2, t//4, 22-t//2),
            pack(31, 8+t, 7-t//8),
            pack(31, 40+t//2+t//4, t)])
    elif mode == 4:
        v = np.maximum(0, 192 + l//4 - mag)
        p = pack(v//8, v//4, v//8)
    else:
        p = np.where(edge, 0x1084, (raw & 0xe71c) | 0x1082)
    if split:
        p = p.copy()
        p[:, :239] = raw[:, :239]
        p[:, 239:241] = [65535, 0]
    return p


def main():
    # Each odd-numbered frame displays the transient badge, the next is clean.
    states = [(m, 112, False) for m in (0, 1, 2, 3, 4, 5, 0)]
    states += [(1, 64, True), (1, 192, False), (0, 192, False), (5, 192, False)]
    previews = []
    for frame in range(21):
        actual = load(ROOT / f".cache/frame{frame}.hex")
        expected = render(frame, *states[(frame+1)//2])
        mismatch = actual != expected
        if frame % 2:
            assert actual[10, 10] != 0 and actual[11, 15] == 0x0864
            assert np.any(actual[16:30, 20:78] == 65535)
            mismatch[10:36, 10:124] = False
        if mismatch.any():
            j, i = np.argwhere(mismatch)[0]
            raise ValueError(f"frame {frame}, ({i},{j}): {actual[j,i]:04x} != {expected[j,i]:04x}")
        if frame in (11, 1, 3, 5, 7, 9):
            previews.append(np.stack(components(actual), axis=2).astype(np.uint8))
        if frame == 13:
            Image.fromarray(np.stack(components(actual), axis=2).astype(np.uint8)).save(ROOT / "doc/split.png")
    # Arrange actual simulator output, starting with the return to RAW.
    tiles = [previews[-1], *previews[:-1]]
    grid = np.vstack([np.hstack(tiles[n:n+2]) for n in (0, 2, 4)])
    Image.fromarray(grid).save(ROOT / "doc/modes.png")
    print("PASS 21 frames, six modes, three thresholds, split and wraparound")


if __name__ == "__main__":
    main()
