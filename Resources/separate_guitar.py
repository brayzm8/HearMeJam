"""Trennt die Gitarre aus einer Aufnahme heraus – mit Demucs (Open Source von Meta), Modell htdemucs_6s.
Das Modell teilt die Musik in Gesang, Schlagzeug, Bass, Gitarre, Piano und Rest; hier wird nur die
Gitarre gespeichert.

Aufruf (macht die App, siehe GuitarSeparator.swift):
    python -I -B separate_guitar.py <Pakete> <eingang.wav> <ausgang.wav>

Eingang und Ausgang: WAV, 16 Bit, Stereo, 44,1 kHz. Der Fortschritt erscheint als „45%“ in der
Fehlerausgabe, daran liest die App ihn ab. Das Modell liegt in TORCH_HOME (Tools/demucs/models).
"""
import sys

packages, source, target = sys.argv[1:4]
sys.path.insert(0, packages)

import wave

import numpy as np
import torch
from demucs.apply import apply_model
from demucs.pretrained import get_model

with wave.open(source, "rb") as file:
    channels, rate = file.getnchannels(), file.getframerate()
    data = np.frombuffer(file.readframes(file.getnframes()), dtype=np.int16)
audio = torch.from_numpy(data.reshape(-1, channels).T.astype(np.float32) / 32768)
if audio.shape[0] == 1:
    audio = audio.repeat(2, 1)

model = get_model("htdemucs_6s")
model.eval()

# Wie beim Original (demucs.separate): vorher auf Mittelwert 0 und Streuung 1 bringen, danach zurück
reference = audio.mean(0)
mean, spread = reference.mean(), reference.std() + 1e-8
normalized = ((audio - mean) / spread)[None]


def separate(device):
    with torch.no_grad():
        return apply_model(model, normalized, device=device, split=True, overlap=0.25, progress=True)[0]


# Auf dem Grafikchip (Apple Silicon) ist es viel schneller; klappt das nicht, auf dem Prozessor
try:
    stems = separate("mps" if torch.backends.mps.is_available() else "cpu")
except RuntimeError:
    stems = separate("cpu")

guitar = stems[model.sources.index("guitar")].cpu() * spread + mean
samples = (guitar.clamp(-1, 1).numpy().T * 32767).astype(np.int16)
with wave.open(target, "wb") as file:
    file.setnchannels(2)
    file.setsampwidth(2)
    file.setframerate(rate)
    file.writeframes(samples.tobytes())
