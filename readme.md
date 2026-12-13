#  (Swift) GUI4OCRmyPDF

This is a side project to learn swiftui.

While on macos there is already a way to ocr pdfs (with https://developer.apple.com/documentation/visionkit ?), I am used to ocr my pdf (https://ocrmypdf.readthedocs.io/en/latest/index.html)
But ocr my pdf has only a cli interface. So I created a simple Swift GUI to help me ocr my pdfs.

During OCR, the app displays the current processing stage, its progress, elapsed
time, and an estimated time remaining for that stage when available. It obtains
progress through a bundled OCRmyPDF plugin; no separate plugin installation is
required.

## Some findings
* To execute shell command line commands, start the shell using Process and pass the command to be executed as a parameter. For zsh, the "-ic" options cause the shell to start in interactive mode ('-i') and execute the command ('-c').
* The GUI assumes that 'ocrmypdf' is installed and can be started via command line. In my case ocrmypdf is under '/opt/homebrew/bin/ocrmypdf'.
* Currently I was only able to run the ocrmypdf command when the sanbox option for the app was disabled.
* Passing the shell output to the SwiftUI text control was a challenge, but was implemented well.
* I'm not quite sure yet if and how to use the existing ButtonStyles

## Interface translations

Interface strings are in `GUI4OCRMyPDF/Translations/<language>.lproj/Localizable.strings`,
with English as the source and fallback. Add a directory using an Apple locale identifier
(for example, `fr.lproj`) to include another language in the next build. The app discovers
bundled translations automatically; the language selector does not require code or Xcode
project changes. Missing translated strings fall back to English. These interface
translations are separate from OCR text languages and from `InfoPlist.strings`.

## Screenshots

![HelpMeOcrMyPDF](Screenshots/HelpMeOcrMyPDF.png)
