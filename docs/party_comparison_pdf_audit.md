# Geprüfte Originalquellen für den Parteienvergleich

Stand: 19.10.2026. Alle 364 Zitateinträge sind gegen die gespeicherten Originalquellen geprüft: 216 PDF-Verweise und 148 Verweise auf Originalwebseiten. Es gibt keine nicht zugeordnete Aussage in diesem Datensatz. Themen ohne belegte Aussage bleiben ausdrücklich als solche gekennzeichnet.

52 verschiedene Originalquellen werden vom Flask-Backend bereitgestellt: 21 unveränderte PDFs und 31 Textfassungen von Originalwebseiten. Die Webseitenansicht ist ausdrücklich als Lesefassung gekennzeichnet und zeigt die ursprüngliche URL. Die Originalquellen von 2019 wurden erhalten.

## Behobene Ursachen

- Fehlende oder falsche physische PDF-Seiten, einschließlich Verwechslungen mit gedruckten Seitenzahlen und Inhaltsverzeichnissen. Kapitelüberschriften führen zur eigentlichen Kapitelstelle.
- 84 abweichende Zitattexte bzw. als Originalzitat bezeichnete Zusammenfassungen wurden durch belegte Originalpassagen ersetzt. Jede Text-, Quellen- und Seitenkorrektur ist in `party_comparison_source_corrections.json` mit Vorher/Nachher dokumentiert. Auszüge und Überschriften sind entsprechend gekennzeichnet.
- Defekte BüSo-PDF-Verweise führen zur offiziellen Textfassung desselben Wahlaufrufs 2025. Der fehlende WerteUnion-Download von 2024 wurde durch die bereits vorhandene Archivkopie des Gründungsprogramms von 2024 ersetzt; kein Programm von 2026 wird als Programm von 2024 ausgegeben.
- PDF-Schriften mit unbrauchbarer Textkodierung erhalten geprüfte Glyphenrechtecke. Für das gescannte WerteUnion-Faltblatt wurden OCR-Wortpositionen verwendet und die zwei verwendeten Passagen im gerenderten Original kontrolliert.
- Markierungen über Seitenwechsel (FREIE WÄHLER/Außenpolitik und MERA25/Gesundheit) bestehen aus getrennten Annotationen je Seite. Ausgelassene Wörter werden nicht mitmarkiert.
- Normale PDF-Größe: maximal physische Seitenbreite bei 96 CSS-Pixeln pro Zoll, auf schmalen Fenstern verkleinert. Die endgültige Breite steht bereits vor dem ersten Seitensprung fest. Suche und Markierung erhöhen den Zoom nicht.
- PDF.js 4.9.155 und sein Worker liegen unter `web/pdfjs/`; die Darstellung benötigt keine Verbindung zu einem PDF.js-CDN.

## Alle 29 Parteien

| Partei | PDF-Einträge | Webseiten-Einträge | Nicht zugeordnet |
| --- | ---: | ---: | ---: |
| SPD | 12 | 0 | 0 |
| CDU | 12 | 0 | 0 |
| Grüne | 12 | 0 | 0 |
| FDP | 0 | 12 | 0 |
| AfD | 12 | 0 | 0 |
| CSU | 12 | 0 | 0 |
| Die Linke | 0 | 12 | 0 |
| FREIE WÄHLER | 12 | 0 | 0 |
| Tierschutzpartei | 0 | 12 | 0 |
| dieBasis | 3 | 9 | 0 |
| Die PARTEI | 6 | 6 | 0 |
| Team Todenhöfer | 12 | 0 | 0 |
| PIRATEN | 0 | 12 | 0 |
| Volt | 12 | 0 | 0 |
| ÖDP | 12 | 0 | 0 |
| SSW | 12 | 0 | 0 |
| Verjüngungsforschung | 0 | 7 | 0 |
| PdH | 12 | 0 | 0 |
| Bündnis C | 0 | 12 | 0 |
| BP | 8 | 4 | 0 |
| MLPD | 0 | 12 | 0 |
| MENSCHLICHE WELT | 12 | 0 | 0 |
| PdF | 12 | 0 | 0 |
| SGP | 0 | 11 | 0 |
| BüSo | 0 | 12 | 0 |
| BÜNDNIS DEUTSCHLAND | 12 | 0 | 0 |
| BSW | 12 | 0 | 0 |
| MERA25 | 14 | 0 | 0 |
| WerteUnion | 11 | 1 | 0 |

CDU und CSU teilen ein gemeinsames Programm; die Tabelle zählt diese gemeinsame Quelle für beide Parteien. Ergänzende Quellen im Datensatz sind ebenfalls in der vollständigen Prüfung aller 364 Einträge enthalten.

## Integrität und Wiederholbarkeit

`backend/data/comparison_sources/index.json` enthält ausschließlich serverseitig freigegebene Originalquellen und ihre SHA-256-Prüfsummen. Dateipfade bleiben innerhalb des Quellenverzeichnisses. Unbekannte URLs werden nicht weitergeleitet. PDF-Markierungen in `assets/data/party_source_locations.json` werden nur verwendet, wenn die geladenen PDF-Bytes genau dieselbe Prüfsumme haben. Bei anderen Dokumentbytes greift die vorhandene Textsuche; bei fehlender Fundstelle bleibt das Dokument lesbar und zeigt einen Hinweis.

Die Original-PDFs sind unverändert. Die gesonderte OCR-Datei ist ein Prüfbeleg, kein bearbeitetes Original. Optionale Prüfwerkzeuge: `backend/requirements-source-audit.txt`.

Prüfung ohne Zugriff auf Parteiserver:

```powershell
.\backend\.venv\Scripts\python.exe backend/scripts/prepare_comparison_sources.py --snapshots --check
```

## Validierung

- 364/364 Zitattexte und Fundstellen gegen Originale geprüft.
- Flutter: 28 Tests erfolgreich, einschließlich aller 364 Einträge, unveränderter 2019-URL, falscher PDF-Prüfsumme, Auslassungen und seitenübergreifender Annotationen.
- Backend: 17 Tests erfolgreich, einschließlich aller 52 Quellen, CORS, abgewiesener fremder/privater URLs, ungültiger Dateipfade und beschädigter Originalkopien.
- Echter Download des offiziellen SPD-PDFs: HTTP 200, 791521 Bytes; Backend-CORS vorhanden.
- Geänderte Dart-Dateien: `flutter analyze --no-pub` ohne Befunde.
- `flutter build web --no-pub`: erfolgreich. Beide lokalen PDF.js-Dateien sind unverändert im Build enthalten.
- Chrome: 79/79 Browserfälle erfolgreich, mit Quellen aller 29 Parteien und aller 52 verwendeten Originaldokumente. Dazu gehören 390px-Fenster, 2019-Webquellen, gescannte Faltblätter und Zitate über Seitenwechsel. Protokoll: `party_comparison_browser_results.json`. PDF.js meldet bei einigen Originalschriften nicht fatale TrueType-Warnungen; keine Laufzeitausnahme. Die betroffenen Seiten wurden gerendert und die Markierungen geprüft.

Bei breiten, kurzen Faltblättern können beide Seiten gleichzeitig sichtbar sein. Der Controller meldet dann die erste sichtbare Seite; geprüft wird zusätzlich, dass die Zielseite sichtbar ist und die gelbe Annotation zur richtigen physischen Seite gehört.

## Geänderte bzw. neue Dateien für die Quellenfunktion

- Daten: `assets/data/party_comparison_2025.json`, `assets/data/party_source_locations.json`.
- Flutter: `lib/models/party_comparison.dart`, `lib/screens/party_comparison_screen.dart`, `lib/screens/source_pdf_screen.dart`, `lib/screens/source_web_screen.dart`.
- Dienste: `lib/services/comparison_pdf_service.dart`, `lib/services/pdf_quote_matcher.dart`, `lib/services/source_quote_match.dart`, `lib/services/verified_pdf_location.dart`.
- Backend: `backend/app.py`, `backend/services/comparison_pdf.py`, `backend/services/comparison_sources.py`, `backend/data/comparison_sources/` (Originale und Prüfsummenregister).
- Prüfwerkzeuge: `backend/scripts/audit_comparison_pdf_sources.py`, `backend/scripts/prepare_comparison_sources.py`, `backend/requirements-source-audit.txt`.
- Web und Abhängigkeiten: `web/index.html`, `web/pdfjs/` (PDF.js inklusive Lizenz), `pubspec.yaml`, `pubspec.lock`.
- Netzwerkfreigabe für PDF-Abrufe: `android/app/src/main/AndroidManifest.xml`, `macos/Runner/DebugProfile.entitlements`, `macos/Runner/Release.entitlements`.
- Tests: `test/party_comparison_test.dart`, `test/pdf_quote_matcher_test.dart`, `test/party_comparison_pdf_audit_test.dart`, `test/comparison_pdf_service_test.dart`, `test/verified_source_locations_test.dart`, `backend/test_comparison_pdf.py`, `backend/test_comparison_sources.py`.
- Nachweise: dieses Dokument, `party_comparison_source_corrections.json`, `party_comparison_browser_results.json`.

## Lokal neu starten

Die laufenden Flutter- und Backend-Prozesse einmal mit Strg+C beenden. Im Projektordner in zwei getrennten Terminals starten:

```powershell
.\backend\.venv\Scripts\python.exe .\backend\app.py
```

```powershell
flutter run -d chrome
```

So werden auch neue Assets, die lokale PDF.js-Version und die neuen Backend-Routen geladen.
