# HandPilot

HandPilot is a small native macOS prototype for working alongside your computer. It uses Apple's on-device Vision hand-pose model to move the pointer and pinch to click or drag, and Speech framework for spoken commands. Pointer and voice actions are sent system-wide, so they work in the frontmost app and across windows.

## Install

HandPilot supports macOS 12 or later. To build and install it on your Mac, install Xcode, open it once, then run `./install-local.sh` from this folder. The script places the app in `~/Applications/HandPilot.app`.

Every push to `main` also builds the app and publishes or replaces the `latest` download in the repository's GitHub Releases. You do not need to start a GitHub Actions run manually. When HandPilot launches, it checks that release and downloads a new ZIP to your Downloads folder if its asset has changed. The app shows the download status at the bottom of its window; replace the app in `~/Applications` with the downloaded release to install it. The app is unsigned, so macOS may require you to Control-click it and choose **Open** the first time.

The first launch needs Camera, Microphone, Speech Recognition, and Accessibility permissions. Accessibility is required for actions in other apps. Grant it in **System Settings → Privacy & Security → Accessibility**.

Keep HandPilot's window available while it runs. The pointer readout shows the live screen coordinates detected from your index finger. Click **Pause** or press Escape to stop camera and voice capture. Voice commands include `click`, `double click`, `right click`, `scroll up`, `scroll down`, `swipe left`, `swipe right`, and `pause`.

The app requests on-device speech recognition when macOS supports it. Hand pose detection runs through Vision on the Mac; frames are not uploaded by this app.
