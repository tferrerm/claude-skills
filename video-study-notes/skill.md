## Metadata
name: Video Study Notes
description: Builds an illustrated study-notes PDF from video2notes.sh output (screenshots, frames.tsv, .srt subtitles), fixing transcription errors in technical terms.

# Study-notes PDF from a video

The goal is a **summary for studying and understanding** the concepts of a video class, not minutes of what was said. A reader should be able to review the topic without rewatching the video, and know which timestamp to jump to for more depth.

## Expected input

A `<name>_notes/` folder (usually zipped) produced by `video2notes.sh`:

- `transcript.srt` (sometimes also `transcript.txt`): Whisper transcription with timestamps.
- `frames/frame_NNN_HH-MM-SS.jpg`: screenshots from the video. The timestamp is in the file name.
- `frames.tsv`: index with columns `file`, `seconds`, `timestamp`, `source` (`scene` = detected scene change, `interval` = filler capture).

If the user sends several folders (several classes), produce one PDF per class unless they ask for a single one.

If something is missing, work with what is there: no screenshots means a PDF without images; a `.txt` without `.srt` means no per-topic timestamps.

## Language

Videos are expected to be in **Spanish** (Rioplatense), but verify it from the transcript before starting. Write the notes in the video's language unless the user asks for another one. If the video is in another language, the misrecognition table in step 3 does not apply as-is: use the same criteria for that language's typical errors.

## Steps

### 1. Inventory

- Unzip into a new, empty directory inside the working directory.
- Read `frames.tsv` and count the screenshots. Get the total duration (last timestamp in the `.srt`).
- Read the whole `.srt`. If it is long, read it in parts, but read **all** of it before writing: the notes are organized by topic, not in reading order.

### 2. Look at every screenshot

Open each image with the Read tool. Screenshots serve two purposes:

1. **Disambiguating the transcript.** Slides show the correct spelling of technical terms, tool names, commands and acronyms. Use them as the primary source for corrections.
2. **Illustrating the notes.** Classify each screenshot as:
   - **Useful**: slide with content, diagram, command or terminal output, tool UI, table.
   - **Discard**: only the instructor's face, black or mid-transition screen, waiting screen or video-call UI, or nearly identical to an already chosen screenshot (keep the most complete one, e.g. the slide with all bullets revealed).

Write a one-line note of what each useful screenshot shows. This is used when placing them in the text.

### 3. Fix the transcript (mentally; no need to rewrite the file)

Whisper transcribing Spanish tends to mangle English terms, acronyms and technical jargon. Correct using, in this order: what the screenshots show, the sentence context, and domain knowledge.

Typical (phonetic, Rioplatense Spanish) errors:

| Transcript | Actual term |
|---|---|
| bpn, ve pe ene | VPN |
| sock, sok | SOC |
| sim, siem, sí em | SIEM |
| e de erre, edr | EDR / XDR |
| fishing | phishing |
| ese ese ache, s s h | SSH |
| de ene ese, dns | DNS |
| guayershark, wire shark | Wireshark |
| en map, enemap | Nmap |
| active directori | Active Directory |
| malguer | malware |
| ransomguer | ransomware |
| fire wall, fayerwol | firewall |
| ids, ips (lowercase) | IDS / IPS |
| ce ve e, cve | CVE |
| mitre atak | MITRE ATT&CK |
| ciber kill chain | Cyber Kill Chain |
| en point | endpoint |
| tisiepí, tcp ip | TCP/IP |
| jash | hash |
| loguear | log, logging |

The table is a guide: apply the same reasoning to any term that makes no sense in Spanish but sounds like an English technical term.

Rules:
- Do not invent. If a term cannot be reconstructed with reasonable confidence, write the best interpretation followed by `[?]` and add it, with its timestamp, to the final section of uncertain terms.
- Write technical terms the way the industry uses them (usually in English), with an explanation in the notes' language the first time they appear.
- Ignore filler words, repetitions, jokes, audio problems, class logistics ("¿me escuchan?", "compartí pantalla") and typical Whisper hallucinations during silences ("Subtítulos realizados por...", "Gracias por ver").

### 4. Build the structure

Split the class into topics using the `.srt` timestamps. Each topic gets a time range `[HH:MM:SS – HH:MM:SS]`. Assign to each topic the useful screenshots whose timestamp falls within its range.

If the instructor returns to a topic later, merge it into the original section (mentioning both ranges) instead of repeating it.

### 5. Write the content

PDF structure:

1. **Title / header**: class title (inferred from the content or the file name), duration, generation date.
2. **What the class covers**: 3–5 lines with the overview and goals.
3. **Table of contents** with each topic's time range.
4. **One section per topic**, with:
   - The concepts explained in your own words, clear and well ordered, not a chronological paraphrase of what the instructor said.
   - **Key terms in bold** the first time they appear.
   - Useful screenshots inserted where they belong, each with a short caption saying what it shows and its timestamp, e.g. *"Figura 3 — Arquitectura de un SOC con SIEM y EDR (00:42:15)"*.
   - Commands, configurations or tool names in code blocks or monospace.
   - Examples or cases the instructor gave, when they aid understanding.
   - If the instructor explains something incompletely or incorrectly, a brief clarification may be added, marked as *Nota*, to distinguish it from the class content.
5. **Glossary**: the class's acronyms and technical terms with a one-line definition.
6. **Suggested practice**: 3–6 concrete hands-on exercises to do yourself (in a lab, VM, free-tier account, CTF, etc.) that consolidate the material. Prefer doing over reading or watching.
7. **Review questions**: 5–10 self-assessment questions, with short answers at the end or in a separate subsection.
8. **Uncertain transcript terms** (only if any): list with timestamp, what Whisper wrote and the proposed interpretation, so the user can check it in the video.

Section names and captions go in the notes' language (Spanish by default).

Target length for a 2–2.5 h class: 8–15 pages and 10–25 images. Favor content density over padding; if the class has little content, the PDF can be shorter.

### 6. Generate the PDF

Load the available PDF skill (e.g. `anthropic-skills:pdf`) with the Skill tool and follow its instructions to build the document.

Formatting requirements:
- A4 size, comfortable margins, 11 pt body, a font with full support for accents and ñ.
- Images resized to ~1000–1200 px wide and JPEG-compressed (quality ~80) to keep the PDF light; displayed at most at text width, without distortion.
- An image must not be separated from its caption by a page break.
- Numbered topic headings, with the time range next to the title.
- File name: `<class-name>_resumen.pdf` (no spaces or special characters).

### 7. Verify

Before delivering:
- Render some pages to images (e.g. `pdftoppm -r 60 -png`) and look at them: images visible and in place, accents correct, no cut-off text or blank pages.
- Check that every cited timestamp exists in the `.srt` or in `frames.tsv`.
- Check that no obvious transcription error remains in the text (search for the forms in the step 3 table).

### 8. Deliver

Send the PDF with SendUserFile. In the reply, in a few lines:
- Number of pages, topics and images used.
- Important uncertain terms worth checking in the video, if any.
- If many screenshots were discarded or some topic lacked images, mention it: it may mean the `video2notes.sh` parameters (`-t`, `-g`, `-G`) should be tuned.

