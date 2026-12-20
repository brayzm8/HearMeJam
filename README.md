<h1 align="center">HearMeJam</h1>

<p align="center"><b>Eine macOS-App für alle, die singen und Gitarre spielen: Sie erkennt den Song, spielt Schlagzeug zu deinem Tempo und zeigt dir, wie ein Gitarren-Video gegriffen wird.</b></p>

<p align="center">
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B_(Detective_26)-111111?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="Swift und SwiftUI" src="https://img.shields.io/badge/Swift-SwiftUI-9E42FF?style=for-the-badge&logo=swift&logoColor=white">
</p>

<p align="center">
  <img alt="Whisper large-v3 lokal" src="https://img.shields.io/badge/Sprache-Whisper_large--v3_lokal-1A1A2E?style=flat-square">
  <img alt="Basic Pitch 270 KB" src="https://img.shields.io/badge/T%C3%B6ne-Basic_Pitch_270_KB-29295E?style=flat-square">
  <img alt="Demucs" src="https://img.shields.io/badge/Gitarre_trennen-Demucs_6_Spuren-3A2E7A?style=flat-square">
  <img alt="Apple Intelligence" src="https://img.shields.io/badge/Detektiv-Apple_Intelligence-4B2A99?style=flat-square">
  <img alt="Keine Konten" src="https://img.shields.io/badge/Konten-keine_n%C3%B6tig-555555?style=flat-square">
</p>

<p align="center">
  <img src="assets/banner.png" alt="HearMeJam-Wortmarke neben einem Griffbrett mit leuchtenden Tönen in einem Pentatonik-Kasten" width="100%">
</p>
<p align="center"><sub>Vier Bereiche, ein Mikrofon. Alles, was hört und erkennt, läuft auf deinem Mac.</sub></p>

> [!IMPORTANT]
> **Neu im Dezember 2026: 04 VIDEO.** Link einfügen, und die App hört heraus, was die Gitarre spielt: Akkorde,
> Saite und Bund jedes Tons, Bends, Slides, Hammer-ons und Pull-offs. Sie zeigt alles synchron zum Video auf
> einem Griffbrett, auf Wunsch mit 50 % oder 75 % Tempo. Bei einer Band trennt sie die Gitarre vorher von
> Gesang, Bass und Schlagzeug.

Gesprochen und gesungen wird mit **Whisper**, Töne erkennt **Basic Pitch**, Instrumente trennt **Demucs**, und der
Detektiv denkt mit **Apple Intelligence**. Alle diese Modelle laufen lokal. Ins Netz geht die App nur für die
Songsuche bei Genius, für Songtexte aus freien Datenbanken und zum Laden von Videos.

Von [brayzm8](https://github.com/brayzm8).

## Die vier Bereiche

| | |
|---|---|
| <img src="assets/jam.png" alt="Bereich JAM: großer Titel SING EINEN SONG, runder Aufnahmeknopf, Zeitleiste über 10 Sekunden"> | <img src="assets/detective.png" alt="Bereich DETECTIVE: Titel WER SINGT DA?, Aufnahmeknopf, Spalten GEHÖRT und ERMITTLUNGSPROTOKOLL"> |
| **01 JAM:** 10 Sekunden singen, Whisper schreibt mit, Genius findet den Song, danach Songtext zum Mitsingen. | **02 DETECTIVE:** Ein Agent mit Apple Intelligence deutet Hörfehler, sucht weiter und löst den Fall erst, wenn der Songtext nachweislich passt. |
| <img src="assets/band.png" alt="Bereich BAND beim Spielen: 108 BPM, SYNC, Mitzählen 1 2 3 4, Takt-Lauf mit Anschlägen, 16-Schritte-Muster für Gitarre, Hi-Hat, Snare und Bass"> | <img src="assets/video.png" alt="Bereich VIDEO: Akkord Bm als Stufe iii in G-Dur, mitlaufende Tabulatur, Griffbrett mit Barré im 2. Bund und Pentatonik-Kasten"> |
| **03 BAND:** Gitarre spielen, nach 10 Sekunden steht das Tempo und ein passendes Schlagzeug setzt bei der „1“ ein. | **04 VIDEO:** Was im Video gespielt wird, als Tab und auf dem Griffbrett, mit Tonart, Stufe und Lage. |

<p align="center">
  <img src="assets/video-techniken.png" alt="VIDEO mit einem Bend: Pfeil mit VOLL über dem 3. Bund der B-Saite, in der Tab 3b5r, Etikett BEND VOLL + ZURÜCK" width="80%">
</p>
<p align="center"><sub>Spieltechniken: ein gezogener und wieder gelöster Bend (<code>3b5r</code>), danach Slide <code>/9</code>, Hammer-on <code>h7</code>, Pull-off <code>p0</code>. Aufgenommen mit synthetischer Testgitarre.</sub></p>

## Messwerte

Alle Zahlen stammen aus Tests auf dem Entwickler-Mac: mit synthetischer Gitarre (Karplus-Strong-Saiten mit
bekannten Akkorden, Techniken und Tempo) und mit zwei echten Aufnahmen, einer Gitarren-Lektion und einem Live-Mitschnitt
mit ganzer Band.

### VIDEO: wie schnell

| Schritt | Aufnahme | Dauer |
|---|---|---:|
| Töne erkennen (Basic Pitch, Core ML) | 3,4-Minuten-Song | **0,85 s** |
| Akkorde, Griffe, Techniken | 3,4-Minuten-Song | **unter 0,1 s** |
| Gitarre von der Band trennen (Demucs) | 5-Minuten-Video | **23 s** |
| Gitarre von der Band trennen (Demucs) | 11-Minuten-Live-Video | **46 s** |

### VIDEO: wie spielbar

Die erste Version suchte für jeden Ton einzeln eine Stelle auf dem Griffbrett. Heute sucht sie die Folge von
**Handlagen**, in der alles greifbar ist, und bevorzugt die Kästen der Pentatonik.

| Gitarren-Lektion, 5 Minuten | vorher | jetzt |
|---|---:|---:|
| Griffe, die keine Hand greifen kann (Spanne über 4 Bünde) | 7 % | **1 %** |
| Zwei Töne gleichzeitig auf derselben Saite | 96 | **2** |
| Sprünge über 5 Bünde in unter 0,4 s | 10 % | **4 %** |
| Töne ohne Anschlag und ohne Technik (meist Fehlerkennungen) | 16 % | **8 %** |

| Live-Mitschnitt mit Band, 11 Minuten | ohne Trennung | mit Demucs |
|---|---:|---:|
| Töne unter A2 (fast immer der Bass) | 186 | **9** |
| Zeit mit erkanntem Akkord | 72 % | **82 %** |

### Synthetische Testgitarre

| Prüfung | Ergebnis |
|---|---|
| G, D, Em, C, F (Barré), Bm (Barré) | alle erkannt, Wechsel auf ±10 ms genau |
| Bend (voll und zurück), Slide, Hammer-on, Pull-off | in jedem Lauf richtig |
| Geschlagen oder gezupft | in jedem Lauf richtig |
| Tempo (BAND-Erkennung) | 100,0 BPM bei 100 BPM |

> [!NOTE]
> **Wo die App an Grenzen stößt:** Derselbe Ton liegt auf der Gitarre oft an zwei, drei Stellen. Aus dem Ton allein
> lässt sich nicht sicher sagen, welche gespielt wird. Die App wählt die musikalisch sinnvollste Lage, sie kann aber eine
> Saite danebenliegen. Ab- und Aufschlag erkennt sie nicht. Am besten klappt es, wenn vor allem die Gitarre zu hören ist.

## So funktioniert's

```mermaid
flowchart LR
    A[YouTube-Link<br>oder Datei] --> B[yt-dlp]
    B --> C{Band?}
    C -- ja --> D[Demucs:<br>nur die Gitarre]
    C -- nein --> E
    D --> E[Basic Pitch:<br>Töne, Tonhöhe, Anschlag]
    E --> F[Techniken<br>Bend · Slide · h · p]
    F --> G[Tonart und<br>Pentatonik]
    G --> H[Akkorde und Griffe]
    H --> I[Handlagen:<br>Saite und Bund]
    I --> J[Griffbrett und Tab<br>synchron zum Video]
```

1. **Mikrofon:** Ein gemeinsames Mikrofon (`Microphone`) läuft, solange die App offen ist, und verteilt
   den Ton an Aufnahme und Spracherkennung. Mit **Stimm-Isolierung** wird die Stimme hervorgehoben.
   Wie stark, bestimmt der Mikrofonmodus von macOS: „Stimmisolierung“ dämpft Instrumente am stärksten.
2. **Spracherkennung:** Der Ton wird auf 16 kHz umgerechnet, gesammelt und etwa jede Sekunde
   von Whisper komplett neu erkannt. So erscheint der Text fast live und wird dabei laufend verbessert.
3. **Songsuche:** Der erkannte Text geht an Genius; die Treffer werden nach Bekanntheit sortiert.
4. **Detective, Text-Agent:** Apple Intelligence deutet Hörfehler, sucht, prüft Kandidaten gegen ihre Songtexte und
   sucht notfalls anders weiter. Gelöst ist ein Fall erst, wenn der Songtext nachweislich passt.
   Verglichen wird auf zwei Spuren: zusammenhängende **Passagen** (bis 100 %) und einzelne markante
   **Wörter** aus verschiedenen Stellen des Songs (bis 80 %, ab fünf Wörtern; Floskeln wie „love“ zählen kaum).
5. **Agenten-Team:** Über das Regler-Icon oben rechts im DETECTIVE-Bereich wird jeder Agent mit einem Klick
   ein- oder ausgeschaltet (bleibt gespeichert). Ein neuer Agent bekommt einen Eintrag in `Team/Agent.swift`
   und einen eigenen Ordner neben `TextAgent/`.
6. **Band:** Wie „Detect Tempo“ in FL Studio: Ab dem ersten Anschlag (das ist die „1“) nimmt die
   Band 10 Sekunden auf und wertet sie am Stück aus. Anschläge erkennt sie am spektralen Fluss
   (viele Tonhöhen werden auf einmal lauter), das klappt auch bei durchklingenden Akkorden. Das Tempo
   ist der Schlag-Abstand, bei dem sich die Aufnahme am besten mit sich selbst deckt, über einen
   Schlag, zwei Schläge und einen ganzen Takt; darüber wird ein Raster gelegt und an den Anschlägen
   fein ausgerichtet. Der Schlagzeuger denkt sich zum Anschlagsmuster einen passenden Beat aus und
   setzt bei der nächsten „1“ ein. Danach hält das Schlagzeug das Tempo wie ein Drumcomputer, und das
   Mikrofon hört nicht mehr hin, sodass sich über Lautsprecher nichts aufschaukeln kann. Stopp mit der
   Leertaste. Beim Stoppen wird die Sitzung mitgeschnitten (`band-sitzung.wav` / `.txt`, beim
   Beenden der App gelöscht).
7. **Video, Trennen:** Spielt eine Band (**MIT BAND**, oben im Link-Feld), trennt **Demucs** erst die Gitarre
   von Gesang, Bass, Schlagzeug und Keyboard, sonst würden deren Töne mit erkannt.
8. **Video, Töne:** Den Ton der Gitarre hört **Basic Pitch** ab: welche Töne wann klingen, wie sich ihre
   Tonhöhe bewegt und wie stark sie angeschlagen werden. Zerhackte Töne werden zusammengefügt. Töne ohne
   Anschlag und ohne Technik, die schon klangen oder schwach sind (Mitschwingen, Obertöne), fallen weg.
9. **Video, Techniken:** Wird ein Ton während des Klingens langsam höher, ist es ein Bend. Ein neuer Ton ohne
   das helle Knacken des Anschlags ist ein Hammer-on (höher), ein Pull-off (tiefer) oder, wenn die Tonhöhe
   durch die Bünde gleitet, ein Slide. Kommen mehrere Saiten kurz nacheinander, wird **geschlagen**, sonst
   **gezupft**.
10. **Video, Musiktheorie:** Die App erkennt abschnittsweise Tonart und Tonleiter (Pentatonik, Blues, Dur, Moll).
    Akkorde der Tonart gewinnen vor fremden (in Moll gehört die Dur-Dominante dazu), schwache kurze Töne außerhalb
    der Tonleiter fallen weg. Akkorde werden alle 0,1 s bewertet; ein Wechsel kostet etwas, damit nichts flackert.
11. **Video, Saite und Bund:** Die Hand hat eine Lage (Zeigefinger an Bund X, erreichbar bis X+4, leere Saiten
    immer). Gesucht wird die Folge von Lagen, in der alle gleichzeitigen Töne greifbar sind, die Hand am seltensten
    springt und die Pentatonik der Tonart einen sauberen Kasten bildet (zwei Töne pro Saite unter vier Fingern).
    Angezeigt werden Tonart, Lage, der Kasten auf dem Griffbrett und die Stufe jedes Akkords (z. B. vi = sechste
    Stufe, klein = Moll). Beim Abspielen lesen Griffbrett und Tab-Leiste laufend die Zeit des Videos ab; auf 50 %
    oder 75 % gestellt, wird es langsamer, ohne tiefer zu klingen.

## Was unterwegs schiefging

| Problem | Was es gelöst hat |
|---|---|
| Die BAND sollte dem Tempo live folgen, mit Echo-Unterdrückung für die Lautsprecher. In der Praxis lief das auseinander. | Wie FL Studio: erst 10 Sekunden aufnehmen, dann am Stück auswerten. Danach hört das Mikrofon nicht mehr hin. |
| `engine.mainMixerNode` anzufassen bricht den Start der Sprachverarbeitung ab (Fehler −10875). | Nie anfassen; ein einziges Mikrofon für die ganze App. |
| Basic Pitch meldet bei völliger Stille *alle* Tonhöhen auf einmal. | Alles unter −60 dB gilt als still. |
| Anschläge an der Lautstärke zu erkennen klappte bei echter Gitarre nicht, weil andere Saiten laut weiterklingen. | Gemessen wird das helle Knacken von Plektrum oder Fingernagel zwischen 3 und 9 kHz. |
| Mit leeren Saiten im Pentatonik-Kasten gewann immer die erste Lage. | Gezählt werden nur die Töne unter den vier Fingern. |
| Der Akkordgriff stand im 1. Bund, während die Töne im 13. gespielt wurden. | Der Griff wird dort gewählt, wo die Hand gerade ist. |
| Ab- oder Aufschlag am Verlauf der Klangfarbe zu erkennen trennte nicht sauber. | Wieder entfernt: lieber keine Pfeile als falsche. |
| Demucs ließ sich unter Python 3.15 nicht installieren. | Nur die Teile installieren, die zum Trennen nötig sind (`--no-deps`). |
| AZLyrics als Songtext-Quelle verstößt gegen deren Nutzungsbedingungen. | Vor der Veröffentlichung entfernt; nur noch LRCLIB und lyrics.ovh. |

## Schnellstart

> [!TIP]
> Voraussetzung ist **Xcode** aus dem App Store. Alles, was die Skripte laden, landet im Projektordner unter
> `Tools/`. Nichts wird global installiert, und `./uninstall.sh` räumt den Rest wieder ab.

```sh
./setup-signing.sh      # einmalig: lokales Signatur-Zertifikat (Mikrofon-Freigabe bleibt über Builds erhalten)
./setup-youtube.sh      # einmalig: yt-dlp für YouTube-Links in Tools/yt-dlp
./setup-guitar.sh       # einmalig: Demucs trennt die Gitarre von der Band, in Tools/demucs (gut 1 GB)
./build.sh install      # bauen und nach /Applications kopieren
open /Applications/HearMeJam.app
```

- `./build.sh` ohne `install` baut nur nach `build/HearMeJam.app`.
- **Songsuche:** Beim ersten Mal fragt die App nach einem kostenlosen Genius-API-Token
  ([genius.com/api-clients](https://genius.com/api-clients)). Er liegt danach im Schlüsselbund.
- **Deinstallieren:** `./uninstall.sh` entfernt alles, was die App außerhalb dieses Ordners angelegt hat (App,
  Whisper-Modell und andere Daten, Einstellungen, Cache, Genius-Token, Zertifikat, Mikrofon-Freigabe). Danach den
  Ordner in den Papierkorb, dann bleibt nichts zurück.

<details>
<summary><b>Hinweise zur Bedienung</b></summary>

- **Bereiche wechseln:** oben in der Kopfzeile oder mit ⌘1 … ⌘4.
- **Mikrofon verweigert?** Systemeinstellungen → Datenschutz & Sicherheit → Mikrofon → HearMeJam
  aktivieren. Zum Zurücksetzen: `tccutil reset Microphone de.patrick.HearMeJam`.
- **Neuer Mac:** Beim ersten Start fragt die App nach dem Mikrofonmodus, dort „Stimmisolierung“ wählen.
- **BAND:** Einfach losspielen, der erste Anschlag ist die „1“. Nach 10 Sekunden setzt das Schlagzeug ein
  und hält das Tempo; Lautsprecher oder Kopfhörer ist egal. Für ein neues Tempo stoppen und neu starten.
  Zählt die Band doppelt oder halb so schnell: **½ / ×2**.
- **VIDEO mit YouTube:** einmal `./setup-youtube.sh` und dann `./build.sh install`. yt-dlp liegt danach
  nur in `Tools/yt-dlp` und in der App. Klappt YouTube irgendwann nicht mehr (YouTube ändert öfter
  etwas), beide Befehle noch einmal ausführen. Videodateien gehen auch ohne yt-dlp: einfach ins
  Fenster ziehen. Leertaste spielt ab, ← → springt 5 Sekunden, in der Tab-Leiste spult Ziehen mit der Maus.

</details>

## Aufbau

<details>
<summary><b>Ordnerbaum</b></summary>

```text
Package.swift                 Abhängigkeiten (WhisperKit)
Sources/HearMeJam/            ein Ordner je Reiter, dazu App und Shared
  App/
    HearMeJamApp.swift        Einstiegspunkt (@main): Mikrofon an, Whisper vorladen, Aufnahmen aufräumen
    ContentView.swift         Fenster-Rahmen: Kopfzeile mit Navigation und INPUT-Pegel, aktiver Bereich
  Jam/                        01 JAM
    JamView.swift             Aufnahme, Transkript, erkannter Song
    LyricsView.swift          Songtext-Ansicht mit Mitsingen
    GeniusTokenSheet.swift    Songsuche einrichten
  Detective/                  02 DETECTIVE: ein Team von Agenten
    DetectiveView.swift       Oberfläche mit Ermittlungsprotokoll, oben rechts der Agenten-Knopf
    Team/                     was alle Agenten betrifft
      Agent.swift             Liste aller Agenten und welche eingeschaltet sind
      AgentPanel.swift        Agenten-Knopf und Übersicht zum Ein- und Ausschalten
    TextAgent/                Agent 01 TEXT: erkennt den Song am gesungenen Text
      TextAgent.swift         der Agent: Runden aus Deuten, breiter Suche und Ermitteln
      TextAgentTools.swift    seine Werkzeuge searchSongs und checkLyrics
      Keywords.swift          Wort-Spur: einzelne markante Wörter irgendwo im Songtext
  Band/                       03 BAND
    BandView.swift            Oberfläche: Tempo, Takt-Lauf, Muster, Latenz messen
    Band.swift                Ablauf: 10 s aufnehmen → Tempo erkennen → Beat ausdenken → mitspielen; Latenz messen
    BandDiagnostics.swift     Mitschnitt der letzten Sitzung (Ton + Protokoll) zum Nachvollziehen
    OnsetDetector.swift       erkennt Anschläge (viele Tonhöhen werden auf einmal lauter)
    TempoDetector.swift       erkennt Tempo und Takt in der Aufnahme, wie „Detect Tempo“
    Beat.swift                der Takt: wann welcher Schlag kommt
    StrumPattern.swift        Anschlagsmuster der Gitarre in 16 Schritten je Takt
    Drummer.swift             denkt sich zum Muster einen passenden Beat aus
    DrumKit.swift             erzeugt die Trommelklänge selbst und spielt sie auf den Schlag
  Video/                      04 VIDEO
    VideoView.swift           Oberfläche: Link-Feld, Video, Akkord, Tab-Leiste, Griffbrett
    VideoStudio.swift         Ablauf: laden → Töne erkennen → Tab → Tempo; Wiedergabe (auch langsamer)
    VideoSource.swift         Link oder Datei → Videodatei (YouTube über yt-dlp)
    ToolRunner.swift          startet yt-dlp und Demucs aus Tools/ und liest den Fortschritt mit
    FretboardView.swift       Griffbrett (Griff, klingende Töne, nächster Griff) und mitlaufende Tab-Leiste
    Analysis/
      GuitarSeparator.swift   trennt die Gitarre von Gesang, Bass, Schlagzeug (Demucs)
      NoteTranscriber.swift   erkennt alle Töne mit Basic Pitch (Spotify), dazu Tonhöhenverlauf und Anschlag
      GuitarTab.swift         Akkorde, Griffe, Saite und Bund für jeden Ton
      Techniques.swift        Bend, Slide, Hammer-on, Pull-off; geschlagen oder gezupft; Geistertöne
      Scales.swift            Musiktheorie: Tonart, Tonleiter, Pentatonik-Kästen, Stufen der Akkorde
      FretboardVision.swift   (in Arbeit, noch nicht eingeschaltet) Bund der Greifhand aus dem Bild
  Shared/                     von mehreren Reitern genutzt
    Microphone.swift          gemeinsames Mikrofon (läuft, solange die App offen ist), Stimm-Isolierung
    AudioRecorder.swift       Aufnahme in eine .m4a-Datei, Wiedergabe
    LiveTranscriber.swift     Spracherkennung mit Whisper, fast live
    WhisperEngine.swift       lädt das Whisper-Modell und erkennt Text
    SongFinder.swift          Songsuche über Genius
    LyricsLoader.swift        Songtexte (LRCLIB, lyrics.ovh)
    LyricsFollower.swift      Zeile-für-Zeile-Verfolgung, Klangcode, Sprache des Songtexts
    Components.swift          Farben, Schriften, Knöpfe, Zeitleiste, Pegel …
Resources/Info.plist          App-Metadaten, u. a. Text für die Mikrofon-Erlaubnis
Resources/separate_guitar.py  lässt Demucs die Gitarrenspur heraustrennen (startet die App)
Resources/BasicPitch.mlpackage  Tonerkennung von Spotify (Apache-Lizenz, BasicPitch-LICENSE.txt), build.sh übersetzt sie
assets/                       Bilder für diese README (aus dem App-Code gerendert)
Tools/AppIcon.swift           zeichnet das App-Icon (→ make-icon.sh)
Tools/yt-dlp/                 yt-dlp für YouTube-Links (von setup-youtube.sh, nicht im Repository)
Tools/demucs/                 Demucs, PyTorch und Modell (von setup-guitar.sh, nicht im Repository)
build.sh                      baut mit SwiftPM, erstellt das .app-Bundle, signiert
setup-youtube.sh              holt yt-dlp in Tools/yt-dlp (nochmal ausführen = aktualisieren)
setup-guitar.sh               holt Demucs mit Modell in Tools/demucs
uninstall.sh                  entfernt alles, was die App außerhalb des Ordners angelegt hat
```

</details>

| Tool | Wofür |
|---|---|
| **Swift / SwiftUI** | Programmiersprache und Oberfläche |
| **AVFoundation** | Mikrofon (`AVAudioEngine` mit Apples Sprachverarbeitung), Aufnahme (`AVAudioFile`), Wiedergabe |
| **WhisperKit** | Whisper-Spracherkennung (Modell large-v3), lokal und robust auch mit Musik im Hintergrund |
| **FoundationModels** | Apple Intelligence als „Gehirn“ des Detektivs (lokal) |
| **Basic Pitch** (Spotify) | kleines neuronales Netz, das alle Töne einer Aufnahme erkennt, auch Akkorde (Core ML) |
| **Demucs** (Meta) | trennt eine Aufnahme in Gesang, Schlagzeug, Bass, Gitarre, Piano und Rest (Modell htdemucs_6s) |
| **Vision** | findet die Hände im Video (für die Bund-Erkennung, in Arbeit) |
| **yt-dlp** | lädt YouTube-Videos; liegt in `Tools/yt-dlp` und wird in die App gepackt (`setup-youtube.sh`) |
| **Genius-API** | Songs anhand von Textzeilen finden (eigener Token, nicht im Repository) |

### Daten

Alles liegt unter `~/Library/Application Support/HearMeJam/`:

- Aufnahmen (`aufnahme-<Datum>.m4a`): nur temporär, werden beim Start und Beenden der App gelöscht
- `Whisper/`: das Whisper-Modell (ca. 1,5 GB, einmaliger Download; die erste Erkennung dauert etwa 20 s)
- `Video/`: das zuletzt geladene Video und die Gitarrenspur, werden beim Start und Beenden der App gelöscht

## Roadmap

- **Bund aus dem Bild:** Wo die Gitarre im Video gut zu sehen ist, liest die App die Lage der Greifhand ab
  (Hände, Halswinkel und Griffbrett findet sie schon; Bundstäbchen und Einlagen noch nicht zuverlässig).
- **Korrigieren per Klick:** eine Note anklicken, die richtige Stelle wählen, und die App legt die ganze Phrase
  in diese Lage um.
- **Zweiter Detektiv-Agent** und ein Koordinator, der die Verdächtigen mehrerer Agenten zusammenführt.

## Rechtliches und fremde Bausteine

- **Songtexte** lädt die App zur Laufzeit aus freien Quellen (LRCLIB, lyrics.ovh) und zeigt sie nur an.
  Sie werden nicht gespeichert und liegen nicht in diesem Repository.
- **Genius:** Für die Songsuche braucht jede Person einen eigenen kostenlosen Genius-API-Token. Er gehört in
  `genius-token.txt` oder den Schlüsselbund, nie ins Repository.
- **YouTube:** Videos über yt-dlp zu laden ist nur für den eigenen Gebrauch zum Üben gedacht. Beachte die
  Nutzungsbedingungen von YouTube und die Rechte an den Videos. Heruntergeladene Videos werden beim Beenden der
  App gelöscht.
- **Bilder in dieser README** sind aus dem App-Code gerendert. Die gezeigten Tabs stammen von synthetischer
  Testgitarre, nicht von fremden Songs.

| Baustein | Lizenz | Wie |
|---|---|---|
| [Basic Pitch](https://github.com/spotify/basic-pitch) (Spotify) | Apache 2.0 | in `Resources/`, Lizenz in `BasicPitch-LICENSE.txt` |
| [WhisperKit](https://github.com/argmaxinc/WhisperKit) (Argmax) | MIT | über den Swift-Paketmanager |
| [yt-dlp](https://github.com/yt-dlp/yt-dlp) | Unlicense | lädt `setup-youtube.sh` |
| [Demucs](https://github.com/facebookresearch/demucs) (Meta) und [PyTorch](https://github.com/pytorch/pytorch) | MIT / BSD | lädt `setup-guitar.sh` |

HearMeJam ist mit keinem dieser Projekte und mit keinem der genannten Dienste verbunden.
