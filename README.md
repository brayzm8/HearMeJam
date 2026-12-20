# HearMeJam

Eine macOS-App, die zuhört, während du singst (auch mit Gitarre), und herausfindet, welcher Song das ist.

## Bauen & Starten

Voraussetzung: **Xcode** (App Store). Gebaut wird mit dem Swift-Paketmanager aus Xcode.

```sh
./setup-signing.sh      # einmalig: lokales Signatur-Zertifikat (Mikrofon-Freigabe bleibt über Builds erhalten)
./setup-youtube.sh      # einmalig: yt-dlp für YouTube-Links in Tools/yt-dlp (nichts wird global installiert)
./setup-guitar.sh       # einmalig: Demucs trennt die Gitarre von der Band, in Tools/demucs (gut 1 GB)
./build.sh install      # bauen und nach /Applications kopieren
open /Applications/HearMeJam.app
```

`./build.sh` ohne `install` baut nur nach `build/HearMeJam.app`.

**Deinstallieren:** `./uninstall.sh` entfernt alles, was die App außerhalb dieses Ordners angelegt hat
(App, Whisper-Modell und andere Daten, Einstellungen, Cache, Genius-Token, Zertifikat, Mikrofon-Freigabe).
Danach den Ordner in den Papierkorb – dann bleibt nichts zurück.

## Aufbau

Die App hat vier Bereiche (oben umschaltbar, auch mit ⌘1 … ⌘4):

| Bereich | Funktion |
|---|---|
| **01 JAM** | 10 Sekunden aufnehmen, live transkribieren, Song über Genius erkennen, Songtext mit Mitsingen |
| **02 DETECTIVE** | Team aus KI-Agenten erkennt vollautomatisch, welcher Song gesungen wird; oben rechts (Regler-Icon) ein- und ausschaltbar |
| **03 BAND** | Nimmt 10 Sekunden Gitarre auf, erkennt Tempo und Muster (wie „Detect Tempo“ in FL Studio) und lässt dann ein passendes Schlagzeug mitspielen |
| **04 VIDEO** | Video-Link (YouTube) oder Datei rein: Die App hört heraus, was gespielt wird, und zeigt es synchron zum Video als Tab und auf dem Griffbrett – auch langsamer |

```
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
Tools/AppIcon.swift           zeichnet das App-Icon (→ make-icon.sh)
Tools/yt-dlp/                 yt-dlp für YouTube-Links (von setup-youtube.sh, nicht im Repository)
Tools/demucs/                 Demucs, PyTorch und Modell (von setup-guitar.sh, nicht im Repository)
build.sh                      baut mit SwiftPM, erstellt das .app-Bundle, signiert
setup-youtube.sh              holt yt-dlp in Tools/yt-dlp (nochmal ausführen = aktualisieren)
setup-guitar.sh               holt Demucs mit Modell in Tools/demucs
uninstall.sh                  entfernt alles, was die App außerhalb des Ordners angelegt hat
```

## Tools

| Tool | Wofür |
|---|---|
| **Swift / SwiftUI** | Programmiersprache und Oberfläche |
| **AVFoundation** | Mikrofon (`AVAudioEngine` mit Apples Sprachverarbeitung), Aufnahme (`AVAudioFile`), Wiedergabe |
| **WhisperKit** | Whisper-Spracherkennung (Modell large-v3), lokal und robust auch mit Musik im Hintergrund |
| **FoundationModels** | Apple Intelligence als „Gehirn“ des Detektivs (lokal) |
| **Basic Pitch** (Spotify) | kleines neuronales Netz, das alle Töne einer Aufnahme erkennt, auch Akkorde (Core ML) |
| **Demucs** (Meta) | trennt eine Aufnahme in Gesang, Schlagzeug, Bass, Gitarre, Piano und Rest (Modell htdemucs_6s) |
| **yt-dlp** | lädt YouTube-Videos; liegt in `Tools/yt-dlp` und wird in die App gepackt (`setup-youtube.sh`) |
| **Genius-API** | Songs anhand von Textzeilen finden (Token in `genius-token.txt`, nicht im Repository) |

## So funktioniert's

1. **Mikrofon:** Ein gemeinsames Mikrofon (`Microphone`) läuft, solange die App offen ist, und verteilt
   den Ton an Aufnahme und Spracherkennung. Mit **Stimm-Isolierung** wird die Stimme hervorgehoben.
   Wie stark, bestimmt der Mikrofonmodus von macOS: „Stimmisolierung“ dämpft Instrumente am stärksten.
2. **Spracherkennung:** Der Ton wird auf 16 kHz umgerechnet, gesammelt und etwa jede Sekunde
   von Whisper komplett neu erkannt. So erscheint der Text fast live und wird dabei laufend verbessert.
3. **Songsuche:** Der erkannte Text geht an Genius; die Treffer werden nach Bekanntheit sortiert.
4. **Detective – Text-Agent:** Apple Intelligence deutet Hörfehler, sucht, prüft Kandidaten gegen ihre Songtexte und
   sucht notfalls anders weiter. Gelöst ist ein Fall erst, wenn der Songtext nachweislich passt.
   Verglichen wird auf zwei Spuren: zusammenhängende **Passagen** (bis 100 %) und einzelne markante
   **Wörter** aus verschiedenen Stellen des Songs (bis 80 %, ab fünf Wörtern; Floskeln wie „love“ zählen kaum).
5. **Agenten-Team:** Über das Regler-Icon oben rechts im DETECTIVE-Bereich wird jeder Agent mit einem Klick
   ein- oder ausgeschaltet (bleibt gespeichert). Ein neuer Agent bekommt einen Eintrag in `Team/Agent.swift`
   und einen eigenen Ordner neben `TextAgent/`.
6. **Band:** Wie „Detect Tempo“ in FL Studio: Ab dem ersten Anschlag (das ist die „1“) nimmt die
   Band 10 Sekunden auf und wertet sie am Stück aus. Anschläge erkennt sie am spektralen Fluss
   (viele Tonhöhen werden auf einmal lauter), das klappt auch bei durchklingenden Akkorden. Das Tempo
   ist der Schlag-Abstand, bei dem sich die Aufnahme am besten mit sich selbst deckt – über einen
   Schlag, zwei Schläge und einen ganzen Takt; darüber wird ein Raster gelegt und an den Anschlägen
   fein ausgerichtet. Der Schlagzeuger denkt sich zum Anschlagsmuster einen passenden Beat aus und
   setzt bei der nächsten „1“ ein. Danach hält das Schlagzeug das Tempo wie ein Drumcomputer, und das
   Mikrofon hört nicht mehr hin – über Lautsprecher kann sich nichts mehr aufschaukeln. Stopp mit der
   Leertaste. Beim Stoppen wird die Sitzung mitgeschnitten (`band-sitzung.wav` / `.txt`, beim
   Beenden der App gelöscht).

7. **Video:** Spielt eine Band (**MIT BAND**, oben im Link-Feld), trennt **Demucs** erst die Gitarre
   von Gesang, Bass, Schlagzeug und Keyboard – sonst würden deren Töne mit erkannt. Das dauert etwa
   ein Viertel der Videolänge. Den Ton der Gitarre hört dann **Basic Pitch** ab: welche Töne wann klingen, wie sich ihre
   Tonhöhe bewegt und wie stark sie angeschlagen werden. Daraus werden Akkorde (alle 0,1 s bewertet,
   ein Wechsel kostet etwas, damit nichts flackert) und für jeden Akkord der Griff, der am besten zu den
   gehörten Tönen passt und nah an der Hand bleibt. Jeder Ton bekommt Saite und Bund – so, wie eine
   Hand es greifen kann: Die Hand hat eine Lage (Zeigefinger an Bund X, erreichbar bis X+4, leere
   Saiten immer); gesucht wird die Folge von Lagen, in der alle gleichzeitigen Töne greifbar sind und die
   Hand am seltensten springt. **Musiktheorie:** Die App erkennt abschnittsweise Tonart und Tonleiter
   (Pentatonik, Blues, Dur, Moll). Lagen, in denen die Pentatonik der Tonart einen sauberen Kasten
   bildet (zwei Töne pro Saite unter vier Fingern), werden bevorzugt – dort greifen Gitarristen.
   Akkorde der Tonart gewinnen vor fremden (in Moll gehört die Dur-Dominante dazu), schwache kurze
   Töne außerhalb der Tonleiter fallen weg. Angezeigt werden Tonart, Lage, der Kasten auf dem Griffbrett
   und die Stufe jedes Akkords (z. B. vi = sechste Stufe, klein = Moll). Zerhackte Töne werden zusammengefügt; Töne ohne Anschlag und ohne
   Technik, die schon klangen oder schwach sind (Mitschwingen, Obertöne), fallen weg. **Techniken:**
   Wird ein Ton während des Klingens langsam höher, ist es ein Bend; ein neuer Ton ohne Anschlag
   (keine plötzliche Lautstärke) ist ein Hammer-on (höher), Pull-off (tiefer) oder – wenn die Tonhöhe
   durch die Bünde gleitet – ein Slide. Setzen viele Saiten auf einmal ein, wird **geschlagen**, sonst
   **gezupft**. Beim Abspielen lesen Griffbrett und Tab-Leiste laufend die Zeit des Videos ab; auf
   50 % oder 75 % gestellt, wird es langsamer, ohne tiefer zu klingen.

## Daten

Alles liegt unter `~/Library/Application Support/HearMeJam/`:
- Aufnahmen (`aufnahme-<Datum>.m4a`): nur temporär, werden beim Start und Beenden der App gelöscht
- `Whisper/`: das Whisper-Modell (ca. 1,5 GB, einmaliger Download)
- `Video/`: das zuletzt geladene Video, wird beim Start und Beenden der App gelöscht

## Hinweise

- **Mikrofon verweigert?** Systemeinstellungen → Datenschutz & Sicherheit → Mikrofon → HearMeJam
  aktivieren. Zum Zurücksetzen: `tccutil reset Microphone de.patrick.HearMeJam`.
- **Neuer Mac:** Beim ersten Start fragt die App nach dem Mikrofonmodus – „Stimmisolierung“ wählen.
- **BAND:** Einfach losspielen, der erste Anschlag ist die „1“. Nach 10 Sekunden setzt das Schlagzeug ein
  und hält das Tempo – Lautsprecher oder Kopfhörer ist egal. Für ein neues Tempo stoppen und neu starten.
  Zählt die Band doppelt oder halb so schnell: **½ / ×2**.
- **VIDEO mit YouTube:** einmal `./setup-youtube.sh` und dann `./build.sh install`. yt-dlp liegt danach
  nur in `Tools/yt-dlp` und in der App. Klappt YouTube irgendwann nicht mehr (YouTube ändert öfter
  etwas), beide Befehle noch einmal ausführen. Videodateien gehen auch ohne yt-dlp: einfach ins
  Fenster ziehen. Bild und Ton nur für dich zum Üben.
- **VIDEO, Grenzen:** Am besten klappt es, wenn im Video vor allem die Gitarre zu hören ist. Wo genau
  auf dem Griffbrett ein Ton gegriffen wird, lässt sich am Ton nur schätzen (derselbe Ton geht oft an
  mehreren Stellen). Ab- oder Aufschlag erkennt die App nicht.

## Rechtliches

- **Songtexte** lädt die App zur Laufzeit aus freien Quellen (LRCLIB, lyrics.ovh) und zeigt sie nur an;
  sie werden nicht gespeichert und liegen nicht in diesem Repository.
- **Genius:** Für die Songsuche braucht jede Person einen eigenen kostenlosen Genius-API-Token (die App
  fragt danach). Er gehört in `genius-token.txt` oder den Schlüsselbund, nie ins Repository.
- **YouTube:** Videos über yt-dlp zu laden ist nur für den eigenen Gebrauch zum Üben gedacht. Beachte die
  Nutzungsbedingungen von YouTube und die Rechte an den Videos; heruntergeladene Videos werden beim
  Beenden der App gelöscht.
- **Fremde Bausteine** (werden nicht mitgeliefert, außer Basic Pitch):

  | Baustein | Lizenz | Wie |
  |---|---|---|
  | Basic Pitch (Spotify) | Apache 2.0 | in `Resources/`, Lizenz in `BasicPitch-LICENSE.txt` |
  | WhisperKit (Argmax) | MIT | über den Swift-Paketmanager |
  | yt-dlp | Unlicense | lädt `setup-youtube.sh` |
  | Demucs (Meta) und PyTorch | MIT / BSD | lädt `setup-guitar.sh` |
