# Neutral expert-cache profile for Qwen4-35B-A3B (40 layers x 256 experts): layers interleaved, no routing trace.
import struct
NL, NE, VER, MAGIC = 40, 256, 1, b"STRP"
ranked = [(l, e) for e in range(NE) for l in range(NL)]
table = [[-1] * NE for _ in range(NL)]
for slot, (l, e) in enumerate(ranked):
    table[l][e] = slot
with open("profile-40x256.bin", "wb") as f:
    f.write(MAGIC + struct.pack("<5I", VER, NL, NE, len(ranked), len(ranked)))
    for l, e in ranked:
        f.write(struct.pack("<HH", l, e))
    for l in range(NL):
        f.write(struct.pack("<%di" % NE, *table[l]))
print("wrote profile-40x256.bin", len(ranked), "pairs")
