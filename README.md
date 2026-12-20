<h1 align="center">HearMeJam</h1>

<p align="center"><b>Deine Musik-Werkstatt auf dem Mac: Sing einen Song, und die App findet ihn. Schau ein Gitarren-Video, und die App zeigt dir, wie es gegriffen wird.</b></p>

<p align="center">
  <img alt="Early Stage" src="https://img.shields.io/badge/Status-Early_Stage-F5A623?style=for-the-badge">
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B_(Detective_26)-111111?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="Swift und SwiftUI" src="https://img.shields.io/badge/Swift-SwiftUI-9E42FF?style=for-the-badge&logo=swift&logoColor=white">
</p>

<p align="center">
  <img alt="Whisper large-v3 lokal" src="https://img.shields.io/badge/Sprache-Whisper_large--v3_lokal-1A1A2E?style=flat-square">
  <img alt="Basic Pitch" src="https://img.shields.io/badge/T%C3%B6ne-Basic_Pitch-29295E?style=flat-square">
  <img alt="Demucs" src="https://img.shields.io/badge/Gitarre_trennen-Demucs-3A2E7A?style=flat-square">
  <img alt="Apple Intelligence" src="https://img.shields.io/badge/Detektiv-Apple_Intelligence-4B2A99?style=flat-square">
  <img alt="Keine Konten" src="https://img.shields.io/badge/Konten-keine_n%C3%B6tig-555555?style=flat-square">
</p>

<p align="center">
  <img src="assets/banner.png" alt="HearMeJam-Wortmarke neben einem Griffbrett mit leuchtenden Tönen in einem Pentatonik-Kasten" width="100%">
</p>
<p align="center"><sub>Songs erkennen, Videos heraushören, ein Mikrofon. Alles, was hört und erkennt, läuft auf deinem Mac.</sub></p>

> [!WARNING]
> **HearMeJam ist in einem frühen Stadium der Entwicklung.** Songerkennung und Videos funktionieren, aber
> noch nicht perfekt: Songs werden manchmal nicht oder falsch erkannt, und die Tabs aus Videos sind eine gute
> Annäherung, keine fehlerfreie Abschrift. Der Beatmaker ist erst eine Idee, an der gearbeitet wird. Rechne mit Ecken und Kanten. Rückmeldungen sind willkommen.

## Worum es geht

Du sitzt mit der Gitarre auf dem Sofa, spielst ein bisschen herum, und plötzlich ist da diese Melodie im Kopf.
Wie heißt der Song nochmal? Wie ging der Text weiter? Wie wird das Solo gegriffen? Normalerweise heißt das:
Gitarre weglegen, Handy oder Laptop holen, tippen, suchen, durch Videos und Tab-Seiten klicken. Bis du etwas
gefunden hast, ist der Moment vorbei.

**HearMeJam dreht das um: Du spielst und singst einfach weiter, und die App hört zu.** Ein Druck auf die
Leertaste, dann sing, was du im Kopf hast, ruhig mit der Gitarre dazu. Die App erkennt den Song und zeigt dir den
Text zum Mitsingen. So bleibst du im Spielen, statt im Internet zu suchen.

### So arbeitet die App

- **Sie hört dich singen:** Eine Spracherkennung (Whisper von OpenAI, lokal auf deinem Mac) schreibt mit, was du
  singst, auch wenn die Gitarre dabei laut ist. Die Stimm-Isolierung von macOS hebt deine Stimme hervor. Den Text
  sieht man fast live, und er wird beim Weitersingen laufend verbessert.
- **Sie findet den Song:** Aus dem, was du gesungen hast, sucht sie über Genius den passenden Titel. Im
  DETECTIVE-Bereich denkt dabei eine KI mit: Sie überlegt, was du gemeint haben könntest, wenn ein Wort falsch
  verstanden wurde, und prüft jeden Treffer gegen den echten Songtext.
- **Sie hört Videos ab:** In VIDEO erkennt ein kleines neuronales Netz (Basic Pitch von Spotify) jeden Ton der
  Gitarre. Musiktheorie (Tonart, Pentatonik, Handlagen) macht daraus eine Tab, die sich auch greifen lässt.

Alles, was hört und erkennt, läuft auf deinem Mac. Ins Internet geht die App nur für die Songsuche, die Songtexte
und zum Laden von Videos.

**Was HearMeJam besonders macht:**

- **Alles in einer App:** Song erkennen, mitsingen und Videos heraushören, ohne zwischen Programmen zu wechseln.
- **Läuft auf deinem Mac:** Sprach- und Tonerkennung, Instrumenten-Trennung und der KI-Detektiv rechnen lokal. Deine Aufnahmen verlassen den Mac nicht.
- **Kein Konto, kein Abo:** Nur für die Songsuche brauchst du einen kostenlosen Genius-Schlüssel.
- **Gedacht für Musiker:** Die Tabs folgen Handlagen und Pentatonik-Kästen, so wie Gitarristen wirklich greifen, statt Töne irgendwo aufs Griffbrett zu setzen.
- **Räumt hinter sich auf:** Aufnahmen und Videos sind nur vorübergehend da. Werkzeuge landen im Projektordner, `./uninstall.sh` entfernt den Rest.

## Die Bereiche

### 01 JAM: Sing es, und die App sagt dir, was es ist

<img src="assets/jam.png" alt="Bereich JAM: großer Titel SING EINEN SONG, runder Aufnahmeknopf, Zeitleiste über 10 Sekunden" width="100%">

Drück die Leertaste und sing 10 Sekunden, auch mit Gitarre dazu. Whisper schreibt fast live mit, was du singst,
Genius sucht passende Songs, und danach siehst du den Songtext. Beim Weitersingen folgt die App dir Zeile für Zeile.

**Lohnt sich, wenn** du einen Song im Kopf hast, aber nicht weißt, wie er heißt, oder den Text zum Mitsingen brauchst.

**Noch nicht perfekt:** Bei undeutlichem Gesang oder lauter Gitarre verhört sich die Erkennung. Seltene Songs findet Genius nicht immer, und nicht zu jedem Song gibt es einen freien Songtext.

### 02 DETECTIVE: Ein KI-Detektiv ermittelt für dich

<img src="assets/detective.png" alt="Bereich DETECTIVE: Titel WER SINGT DA?, Aufnahmeknopf, Spalten GEHÖRT und ERMITTLUNGSPROTOKOLL" width="100%">

Sing einfach los, der Detektiv arbeitet von selbst. Apple Intelligence überlegt, was du gemeint haben könntest,
wenn Wörter falsch verstanden wurden, sucht in mehreren Runden und prüft jeden Verdächtigen gegen den echten
Songtext. Gelöst ist der Fall erst, wenn der Text nachweislich passt. Im Ermittlungsprotokoll siehst du jeden Schritt.

**Lohnt sich, wenn** JAM nichts findet, weil du nur Bruchstücke kennst oder dich verhört hast.

**Noch nicht perfekt:** Braucht macOS 26 mit Apple Intelligence. Das lokale Modell ist manchmal unzuverlässig. Bisher gibt es einen Agenten; weitere sind geplant.

### 04 VIDEO: Sieh, wie es gespielt wird

<img src="assets/video.png" alt="Bereich VIDEO: Akkord Bm als Stufe iii in G-Dur, mitlaufende Tabulatur, Griffbrett mit Barré im 2. Bund und Pentatonik-Kasten" width="100%">

YouTube-Link einfügen oder ein Video ins Fenster ziehen. Die App hört heraus, was die Gitarre spielt, und zeigt es
synchron zum Video:

- **Akkord** groß, mit seiner Stufe in der Tonart und dem nächsten Akkord
- **Tabulatur**, die unter dem Abspielkopf durchläuft
- **Griffbrett** mit Griff, klingenden Tönen und dem Pentatonik-Kasten, in dem gerade gespielt wird
- **Spieltechniken:** Bend, Slide, Hammer-on und Pull-off, dazu ob geschlagen oder gezupft wird
- **Langsamer abspielen** mit 50 % oder 75 %, ohne dass es tiefer klingt

Spielt im Video eine ganze Band, trennt die App die Gitarre vorher von Gesang, Bass und Schlagzeug.

<img src="assets/video-techniken.png" alt="VIDEO mit einem Bend: Pfeil mit VOLL über dem 3. Bund der B-Saite, in der Tab 3b5r, Etikett BEND VOLL + ZURÜCK" width="100%">
<sub>Ein gezogener und wieder gelöster Bend (<code>3b5r</code>), danach Slide <code>/9</code>, Hammer-on <code>h7</code>, Pull-off <code>p0</code>. Die Bilder hier zeigen eine synthetische Testgitarre.</sub>

**Lohnt sich, wenn** du ein Stück aus einem Video nachspielen willst und keine Tab dazu findest.

**Noch nicht perfekt:** Derselbe Ton liegt auf der Gitarre oft an mehreren Stellen. Aus dem Ton allein kann die App nicht immer erkennen, auf welcher Saite gespielt wird; sie wählt die musikalisch sinnvollste Lage, die aber manchmal falsch ist. Ab- und Aufschlag erkennt sie nicht. Am besten klappt es, wenn vor allem die Gitarre zu hören ist. Die Bund-Erkennung aus dem Bild ist noch in Arbeit.

### In Arbeit: der Beatmaker

Die Idee: Du spielst ein paar Takte Gitarre, und die App hört dein Tempo und deinen Rhythmus heraus, wie
„Detect Tempo“ in FL Studio. Dann denkt sie sich einen passenden Beat aus und setzt bei der nächsten „1“ mit dem
Schlagzeug ein. So hast du zum Üben sofort eine Band, ohne Metronom und ohne Drum-Spur aus dem Internet.

Der Bereich BAND ist schon in der App zu sehen, funktioniert aber noch nicht zuverlässig und wird gerade
weiterentwickelt.

## Was die App heute schon schafft

Ein paar Zahlen aus unseren Tests, damit du einschätzen kannst, wo die App steht:

| Was | Ergebnis |
|---|---|
| Töne eines 3,4-Minuten-Songs erkennen | unter 1 Sekunde |
| Gitarre aus einem 5-Minuten-Video herausrechnen | etwa 23 Sekunden |
| Akkorde und Spieltechniken bei einer sauberen Testgitarre | in jedem Testlauf richtig |
| Griffe, die keine Hand greifen kann, in einer echten Gitarren-Lektion | 1 % (anfangs 7 %) |

Bei echten Aufnahmen, besonders live und mit Band, sind die Ergebnisse spürbar ungenauer als bei der Testgitarre.

## Schnellstart

> [!TIP]
> Voraussetzung ist ein Mac mit **Xcode** aus dem App Store. Alles, was die Skripte laden, landet im Projektordner
> unter `Tools/`. Nichts wird global installiert.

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
- **VIDEO mit YouTube:** einmal `./setup-youtube.sh` und dann `./build.sh install`. Klappt YouTube irgendwann
  nicht mehr (YouTube ändert öfter etwas), beide Befehle noch einmal ausführen. Videodateien gehen auch ohne
  yt-dlp: einfach ins Fenster ziehen. Leertaste spielt ab, ← → springt 5 Sekunden, in der Tab-Leiste spult Ziehen
  mit der Maus.

</details>

## So funktioniert's

Für alle, die wissen wollen, was hinter den Kulissen passiert.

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

<details>
<summary><b>Alle Schritte im Detail</b></summary>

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
6. **Band (in Arbeit):** Wie „Detect Tempo“ in FL Studio: Ab dem ersten Anschlag (das ist die „1“) nimmt die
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

## Wie es weitergeht

Das sind die nächsten Schritte, um aus dem frühen Stadium herauszukommen:

- **Bund aus dem Bild:** Wo die Gitarre im Video gut zu sehen ist, liest die App die Lage der Greifhand ab
  (Hände, Halswinkel und Griffbrett findet sie schon; Bundstäbchen und Einlagen noch nicht zuverlässig).
- **Korrigieren per Klick:** eine Note anklicken, die richtige Stelle wählen, und die App legt die ganze Phrase
  in diese Lage um.
- **Beatmaker (BAND):** Tempo und Rhythmus zuverlässig erkennen, damit das Schlagzeug sicher mitspielt.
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
