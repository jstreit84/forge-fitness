# Forge

A personal fitness app for iPhone and Apple Watch: Hevy-style workout logging, photo food logging with AI macro
estimates, and your Apple Health data in one place.

## Put it on your phone

You need a Mac with Xcode 16 or newer, an iPhone on iOS 17 or newer, and an Apple Watch on watchOS 10 or newer.

1. Open `Forge.xcodeproj` in Xcode.
2. In Xcode's settings, under Accounts, sign in with your Apple ID.
3. Click the blue Forge project icon, then Signing & Capabilities. For **both** the Forge and ForgeWatch targets, choose
   your team. If Xcode says the bundle ID is taken, change the ending in `Config/Forge.xcconfig`.
4. Plug in the iPhone and turn on Developer Mode on the phone and the watch (Settings, Privacy & Security).
5. Choose the **Forge** scheme and your iPhone, then press Run. If the watch app doesn't appear by itself, install it from
   the Watch app on the phone, or run the **ForgeWatch** scheme.
6. In Forge, tap **Connect Apple Health** and allow everything you want it to use.
7. For photo logging, add an Anthropic API key in Settings. Create one at platform.claude.com.

With a free Apple ID, the app stops opening after 7 days until you run it from Xcode again. The paid Apple Developer
Program removes that limit and is needed for TestFlight or the App Store.

## Bringing your Hevy history

In Hevy, export your workouts as CSV. In Forge, go to Settings, **Import from Hevy (CSV)**. Weights, reps, RPE, notes,
warm-ups and supersets come across. Distances do not. Importing the same file twice does not create duplicates.

## Building a workout

In the Train tab, **Build a workout** asks which muscles you want to train and what equipment you have, then suggests
exercises that fit. Tap one for step-by-step instructions, or the arrows to swap it. Tapping an exercise's picture shows the same
instructions during a workout. Each built-in exercise has an animated figure, drawn by the app from the poses in
`App/Services/ExerciseMotionData.swift`, so it works offline. The video button opens a YouTube search.

## Targets

When you start a routine, Forge suggests a weight and reps for each set and says why. It adds weight once you reach the top
of the rep range on every top set, otherwise it asks for another rep. It repeats the last session if that was near your
limit, and goes about 10% lighter after a stall or three weeks away. Pick your training goal in Settings, or turn targets
off there. Ticking a set without typing logs the target, so correct the numbers if you did something different.

## Diets

In the Food tab, tap **Diet** to follow one or more of ten diets. AI estimates then flag foods that may not fit, keto and
carnivore offer matching macro goals, and intermittent fasting adds an eating-window timer. Flags are best guesses from a
photo or description. Don't rely on them for celiac disease or allergies.

## Recipes

**Recipe ideas** in the Food tab asks the AI for three new recipes that fit your diets and the macros you have left today.
You can name ingredients you have, save the ones you like, and log a serving with one tap. The macros are estimates.

## How it fits together

| Folder | What's there |
| --- | --- |
| `Shared` | Code used by both apps: exercises, workout logic, phone and watch sync |
| `App` | iPhone app. `Services` has storage, Apple Health, food AI and Hevy import |
| `Watch` | Watch app, including the workout session that records heart rate |
| `Tests` | Unit tests |
| `scripts` | Rebuild the Xcode project, or check syntax without a Mac |

- Workouts, routines and meals are stored on the phone only. There is no account, server or cloud backup.
- The phone and the watch each hold the workout in progress, and the newest edit wins. If the watch recorded the
  workout, the watch saves it to Apple Health. Otherwise the phone does.
- Photos are shrunk and stripped of location, then sent to Anthropic from the phone.

## Before giving it to other people

The API key is entered on the phone and used directly from it. That is fine for you alone. A public release needs a small
server that holds the key, plus a privacy policy and App Store review of the health features.
