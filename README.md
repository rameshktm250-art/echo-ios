# ECHO for iOS

A native iPhone and iPad app for **ECHO** (https://echo.srpitl.com).

The app runs the live ECHO site inside a native shell, so **every ECHO feature works** (Intranet, My Work,
CRM, Databases, Member Directory, E-Sign, HR, Performance, Docs, Helpdesk, Events, Org Chart, search,
notifications, notes, calendar). Anything added to the website later shows up in the app automatically,
with no app update needed.

## What the app adds on top of the website

| Feature | Details |
|---|---|
| Floating dock | Meta-style glass icon dock (as in Gen3 Connect): Home · My Work · CRM · Databases · HR · All. A highlight glides between tabs, teal "echo" rings ripple out on tap, and it shrinks to 3 icons when you scroll down (scroll up or tap to open it). Tap the current tab again to go back to its start page. Hides while typing |
| Launcher | The grid button (or long-press the dock) opens a floating card with every ECHO module (Workspace: Home, My Work, CRM, Databases, HR, Directory, E-Sign. Intranet: Feed, Performance, Docs, Helpdesk, Events, Org Chart) plus app settings |
| Animations | Splash echo, pages slide between tabs and fade in on load, springy buttons, staggered launcher tiles, swipe-to-close launcher, animated lock and offline screens. All follow iOS Reduce Motion |
| Stay signed in | Your ECHO session is kept in the iPhone Keychain, so you don't have to sign in every launch |
| Sign-in | Email + password works. "Continue with Google" stays inside the app (and pop-up style sign-in is supported) |
| Face ID / Touch ID lock | Optional (launcher → App). Hides ECHO in the app switcher and asks to unlock when you come back |
| Uploads | Attach files from Files, Photos, or take a photo / scan with the camera |
| Downloads | Exports, attachments and PDFs open in a preview with Share, Save to Files and Print |
| Meetings and external links | "Join Meeting" opens the Google Meet app (or Safari). Google Calendar, Drive etc. open in their apps. Email and phone links open Mail/Phone |
| Pull to refresh | On every page |
| Swipe back / forward | Edge-swipe navigation like Safari |
| Light / dark theme | The app's bars follow whichever ECHO theme you pick on the site |
| Offline screen | A clear "You're offline" screen with Try Again, instead of a blank page |
| Pop-ups, alerts, confirms | Site dialogs (confirm delete, prompts) show as native iOS alerts |
| Camera / mic / location | Permission prompts for pages that need them (for example attendance check-in) |
| Home-screen quick actions | Long-press the icon: My Work, CRM, HR, Member Directory |
| Deep links | `echo://crm`, `echo://hr`, `echo://my-work`, or any ECHO path such as `echo://intranet/events` |
| iPad | Full iPad support, all orientations |

## Build it (free, no Mac needed). Same method as RideLink

1. **Create a new GitHub repository**, for example `echo-ios` (private is fine).
2. **Upload everything in this folder** to it, including the hidden `.github` folder.
   *On a Mac, press Cmd+Shift+. in Finder to see hidden folders before dragging.*
   If the web uploader skips `.github`, use **Add file → Create new file**, name it
   `.github/workflows/ios-unsigned.yml` and paste in the contents of that file.
3. Go to **Actions → iOS unsigned IPA → Run workflow**. It takes about 5–10 minutes.
4. When it's green, open **Releases** and download **ECHO-unsigned.ipa**.

## Install on your iPhone (Sideloadly)

1. Open **Sideloadly** on your PC, plug in the iPhone, drag in `ECHO-unsigned.ipa`, enter your Apple ID and press **Start**.
2. On the iPhone: **Settings → General → VPN & Device Management → your Apple ID → Trust**.
3. iOS 16 or later: turn on **Settings → Privacy & Security → Developer Mode** if asked, then restart.
4. Open ECHO and sign in.

With a free Apple ID, sideloaded apps must be re-signed every **7 days** (Sideloadly can auto-refresh),
and you can have up to 3 sideloaded apps at once (RideLink counts as one).

## Good to know

* **Push notifications** (alerts when the app is closed) need a paid Apple Developer account ($99/yr)
  and server-side work on ECHO. They can't be done with a free Apple ID. In-app notifications (the bell) work normally.
* **Google sign-in:** Google sometimes blocks sign-in inside apps. If "Continue with Google" shows
  "This browser or app may not be secure", use email + password instead. "Forgot Password?" on the login page lets you set one.
* **Publishing to the App Store / TestFlight for the whole team** needs a paid Apple Developer account. The same
  project can be signed and uploaded from Xcode once you have one (bundle ID `com.srpitl.echo`).

## Changing things

* Dock tabs, launcher modules, and which sites stay in-app: `EchoApp/AppConfig.swift`
* App name, permissions text, quick actions: `Support/Info.plist`
* Icon: replace `EchoApp/Assets.xcassets/AppIcon.appiconset/icon-1024.png` (1024×1024 PNG, no transparency),
  or re-run `python3 tools/make_icons.py .`
* Build a new version: run the workflow again (or push a tag like `v1.1`).

## Project layout

```
.github/workflows/ios-unsigned.yml   GitHub Mac build → unsigned .ipa + Release
project.yml                          XcodeGen project definition
Support/Info.plist                   App settings & permission messages
EchoApp/
  AppConfig.swift                    ECHO URL, tabs, More list, link rules, deep links
  AppDelegate.swift / SceneDelegate.swift
  MainTabBarController.swift         Page container + dock
  WebViewController.swift            The ECHO page: navigation, downloads, pop-ups, alerts, theme
  FloatingDock.swift                 Floating Meta-style dock
  LauncherViewController.swift       All-modules launcher + settings
  Motion.swift                       Shared animations (echo rings, springs)
  CookieVault.swift                  Keeps you signed in (Keychain)
  AppLock.swift                      Face ID / Touch ID lock
  Views.swift                        Offline and lock screens
  Assets.xcassets                    Icon, launch logo, colours
```
