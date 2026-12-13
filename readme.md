#  (Swift) GUI4OCRmyPDF

This is a side project to learn swiftui.

While on macos there is already a way to ocr pdfs (with https://developer.apple.com/documentation/visionkit ?), I am used to ocr my pdf (https://ocrmypdf.readthedocs.io/en/latest/index.html)
But ocr my pdf has only a cli interface. So I created a simple Swift GUI to help me ocr my pdfs.

During OCR, the app displays the current processing stage, its progress, elapsed
time, and an estimated time remaining for that stage when available. It obtains
progress through a bundled OCRmyPDF plugin; no separate plugin installation is
required.

## Some findings
* OCRmyPDF is launched with `Process` via `zsh`, using the app's configured PATH.
* The GUI assumes that 'ocrmypdf' is installed and can be started via command line. In my case ocrmypdf is under '/opt/homebrew/bin/ocrmypdf'.
* Currently I was only able to run the ocrmypdf command when the sanbox option for the app was disabled.
* Passing the shell output to the SwiftUI text control was a challenge, but was implemented well.
* I'm not quite sure yet if and how to use the existing ButtonStyles

## Finder Service

In Finder, select one or more PDFs and choose **Services > OCR Selected PDF**. The app processes them sequentially using its current settings and writes the results beside the source PDFs unless in-place processing is enabled.

Install the app in Applications and open it once to register the service. If it does not appear, log out and back in, and check that it is enabled in System Settings > Keyboard > Keyboard Shortcuts > Services.
The Finder service name follows the macOS language, independently of the app's interface language.

## App updates

Open **Help > Check for Updates…** to install a newer stable GitHub release and
relaunch the app. **Help > Automatically Check for Updates** controls the daily
background check. An update requested during OCR waits for the job to finish.

Download the first updater-enabled build from [GitHub Releases](https://github.com/pddd/GUI4OCRMyPDF/releases)
and install it in Applications. Future releases use a stable tag such as
`v0.1.2` and an attached `GUI4OCRMyPDF-v0.1.2.zip` containing the signed
app. The app's bundle version must match the tag version.

## Interface translations

Translations are in `GUI4OCRMyPDF/<language>.lproj/`: `Localizable.strings` for the
interface and `ServicesMenu.strings` for the Finder service. Use the files in `en.lproj`
as sources and retain their keys in translated files. The service key must match the
default menu name in `Info.plist`. To add a language, add its files to the corresponding
localization groups in Xcode. The interface language selector discovers bundled
translations automatically; missing strings fall back to English. Interface translations
are separate from OCR text languages.

## Screenshots

![HelpMeOcrMyPDF](Screenshots/HelpMeOcrMyPDF.png)
