"""Generate original demo MIDI and synthesized drum samples. Standard library only."""
import math
import random
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RATE = 44100
TAU = 2 * math.pi


def write_wave(path, values):
    peak = max(abs(v) for v in values) or 1
    pcm = b''.join(struct.pack('<h', int(max(-1, min(1, v / peak * .82)) * 32767)) for v in values)
    with wave.open(str(path), 'wb') as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(pcm)


def make_drums():
    for index, (name, duration) in enumerate([
        ('kick', .50), ('snare', .40), ('hat', .19), ('tom_high', .49),
        ('tom_low', .61), ('crash', 1.55), ('ride', .92)]):
        rng = random.Random(108 + index)
        phase = low = previous = 0.0
        values = []
        for n in range(int(duration * RATE)):
            t = n / RATE
            noise = rng.uniform(-1, 1)
            low += .09 * (noise - low)
            high = noise - previous
            previous = noise
            attack = min(1, t * 2000)
            if name == 'kick':
                phase += TAU * (48 + 125 * math.exp(-t * 37)) / RATE
                v = math.sin(phase) * math.exp(-t * 10) + .17 * high * math.exp(-t * 105)
            elif name == 'snare':
                phase += TAU * (175 + 60 * math.exp(-t * 38)) / RATE
                v = (.48 * math.sin(phase) + .17 * math.sin(phase * 1.47)) * math.exp(-t * 21)
                v += .75 * (noise - low) * math.exp(-t * 13)
            elif name.startswith('tom'):
                freq = 175 if name == 'tom_high' else 105
                phase += TAU * (freq + 65 * math.exp(-t * 24)) / RATE
                v = (math.sin(phase) + .24 * math.sin(phase * 1.53)) * math.exp(-t * 9)
                v += .12 * high * math.exp(-t * 55)
            else:
                decay = {'hat': 36, 'crash': 3.8, 'ride': 6.5}[name]
                metal = sum(math.sin(TAU * f * t) for f in (2317, 3271, 4111, 5279, 6713, 8221)) / 6
                bell = math.sin(TAU * 1134 * t) * (.3 if name == 'ride' else .04)
                v = (.55 * high + .75 * metal + bell) * math.exp(-t * decay)
            values.append(attack * v * min(1, (duration - t) * 120))
        write_wave(ROOT / 'assets' / 'audio' / (name + '.wav'), values)


def vlq(n):
    parts = [n & 127]
    n >>= 7
    while n:
        parts.append((n & 127) | 128)
        n >>= 7
    return bytes(reversed(parts))


def track(events):
    result = bytearray()
    last = 0
    for tick, priority, payload in sorted(events, key=lambda e: (e[0], e[1])):
        result.extend(vlq(tick - last))
        result.extend(payload)
        last = tick
    result.extend(b'\x00\xff\x2f\x00')
    return b'MTrk' + struct.pack('>I', len(result)) + result


def make_song():
    ppq = 480
    conductor = [(0, 0, b'\xff\x03\x0cNeon Circuit'),
                 (0, 1, b'\xff\x58\x04\x04\x02\x18\x08'),
                 (0, 2, b'\xff\x51\x03' + int(60_000_000 / 112).to_bytes(3, 'big')),
                 (8 * 4 * ppq, 2, b'\xff\x51\x03' + int(60_000_000 / 120).to_bytes(3, 'big'))]
    drums = [(0, 0, b'\xff\x03\x05Drums')]
    music = [(0, 0, b'\xff\x03\x08KeysBass'), (0, 1, bytes([0xc0, 4])),
             (0, 1, bytes([0xc1, 33])), (0, 1, bytes([0xb0, 7, 94])),
             (0, 1, bytes([0xb1, 7, 100]))]

    def note(events, tick, channel, pitch, velocity, length):
        events.append((tick, 3, bytes([0x90 | channel, pitch, velocity])))
        events.append((tick + length, 2, bytes([0x80 | channel, pitch, 0])))

    progression = [(45, 57, 60, 64), (41, 57, 60, 65), (48, 55, 60, 64), (43, 55, 59, 62)]
    for bar in range(16):
        base = bar * 4 * ppq
        section = bar // 4
        chord = progression[bar % 4]
        for eighth in range(8):
            tick = base + eighth * ppq // 2
            if bar % 4 == 3 and eighth >= 6:
                continue
            note(drums, tick, 9, 42, 77 if eighth % 2 == 0 else 55, 80)
        for beat in (1, 3):
            if not (bar % 4 == 3 and beat == 3):
                note(drums, base + beat * ppq, 9, 38, 108 if beat == 1 else 101, 100)
        kicks = [0, 2] + ([2.5] if section >= 1 else []) + ([3.5] if section == 3 else [])
        for beat in kicks:
            note(drums, base + int(beat * ppq), 9, 36, 112 if beat == 0 else 92, 90)
        if bar % 4 == 0:
            note(drums, base, 9, 49, 105, 160)
        if bar % 4 == 3:
            for j, pitch in enumerate([50, 48, 45, 41]):
                note(drums, base + 3 * ppq + j * ppq // 4, 9, pitch, 88 + j * 5, 85)
        for beat in range(4):
            note(music, base + beat * ppq, 1, chord[0] + (12 if beat == 3 else 0), 83, 340)
        for beat in (0, 2):
            for pitch in chord[1:]:
                note(music, base + beat * ppq, 0, pitch, 69, 770)
    header = b'MThd' + struct.pack('>IHHH', 6, 1, 3, ppq)
    (ROOT / 'assets' / 'songs' / 'neon_circuit.mid').write_bytes(header + track(conductor) + track(drums) + track(music))


if __name__ == '__main__':
    (ROOT / 'assets' / 'audio').mkdir(parents=True, exist_ok=True)
    (ROOT / 'assets' / 'songs').mkdir(parents=True, exist_ok=True)
    make_drums()
    make_song()
    print('Original MIDI and drum samples generated.')
