# LiveMemoji

A trial: can an app of our own show the owner's Memoji alive, in 3D, with Apple's engine?

- `App/Engine.m` loads the system's AvatarKit, AvatarPersistence and AvatarUI at run time. These are private, so
  the app is for the owner's own iPhone and cannot go to the App Store.
- It first tries to read the Memoji saved on the phone. If iOS refuses, Apple's own editor opens inside the app and
  saves into the app.
- `probe/dump.m` lists the engine's calls as the current iOS has them.
- The `App` workflow builds `LiveMemoji-unsigned.ipa` and takes simulator screenshots. Install it with Sideloadly.
