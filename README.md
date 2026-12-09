# HandPilot

HandPilot is a small native macOS prototype for working alongside your computer. It uses Apple's on-device Vision hand-pose model to move the pointer and pinch to click or drag, and Speech framework for spoken commands. Pointer and voice actions are sent system-wide, so they work in the frontmost app and across windows.

## Run

The app supports macOS 12 or later. You can build it by opening `HandPilot.xcodeproj` in Xcode and running the `HandPilot` app target, or use the GitHub Actions workflow to build a downloadable ZIP on a GitHub-hosted Mac. The first launch needs Camera, Microphone, Speech Recognition, and Accessibility permissions. Accessibility is required for actions in other apps. Grant it in **System Settings → Privacy & Security → Accessibility**.

To download a GitHub build, push the project to a GitHub repository, open its **Actions** tab, choose **Build HandPilot for macOS**, and click **Run workflow**. When the run finishes, download the **HandPilot-macOS** artifact at the bottom of the run summary and unzip it. The app is unsigned, so macOS may require you to Control-click it and choose **Open** the first time.

Keep HandPilot's window available while it runs. Click **Pause** or press Escape to stop camera and voice capture. Voice commands include `click`, `double click`, `right click`, `scroll up`, `scroll down`, `swipe left`, `swipe right`, and `pause`.

The app requests on-device speech recognition when macOS supports it. Hand pose detection runs through Vision on the Mac; frames are not uploaded by this app.
