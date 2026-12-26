# Calendar Meet

Adds "Google Meet" to the Location or Video Call list in the macOS Calendar app.
Picking it creates a real Meet room through Google's Meet API and puts the join
link on the event.

- `App/` is a small Mac app. You open it once to sign in to Google.
- `Extension/` is the Calendar add-on. Calendar runs it when you pick Google Meet.
- `Shared/` holds the Google sign-in and the call that creates the meeting. Both
  parts read the same saved sign-in from a shared keychain group on your Mac.

There is no ready-made download. You build the app yourself, with your own
Google client ID and your own Apple team.

## What you need

- macOS 14 or later
- Xcode, signed in with your Apple developer account
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- A Google account that can create Meet meetings

## One-time Google setup

1. In Google Cloud Console, create a project (or reuse one).
2. APIs and Services, Library: turn on the **Google Meet REST API**.
3. OAuth consent screen: with Google Workspace, choose **Internal**, so only
   people in your organization can use it. Otherwise choose **External**, leave
   it in testing and add yourself as a test user. Google ends a test user's
   sign-in after 7 days, so you would sign in again each week.
4. Add the scope `https://www.googleapis.com/auth/meetings.space.created`.
5. Credentials, Create credentials, OAuth client ID, type **iOS**. Enter the
   bundle ID you will use as `APP_BUNDLE_ID` below, then copy the client ID.

## Build and install

```bash
cp Config.example.xcconfig Config.xcconfig
```

Fill in the three values in `Config.xcconfig`, then:

```bash
xcodegen generate
xcodebuild -project CalendarMeet.xcodeproj -scheme CalendarMeet -configuration Release -derivedDataPath build -allowProvisioningUpdates build
mkdir -p ~/Applications
cp -R "build/Build/Products/Release/Calendar Meet.app" ~/Applications/
open "$HOME/Applications/Calendar Meet.app"
```

Sign in, click "Make a test meeting" to check it works, then quit and reopen
Calendar.

## What it stores

Your Google sign-in is kept in your Mac's keychain. The app talks only to
Google. It asks for your email address, to show which account is signed in, and
for permission to create Meet rooms.

## License

[MIT](LICENSE). This project is not affiliated with or endorsed by Google or
Apple. Google Meet is a trademark of Google LLC.
