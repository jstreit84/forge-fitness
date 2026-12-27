#!/bin/sh
# Compiles and tests the code that doesn't need Apple's frameworks. Works on Linux with Swift installed.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/Sources/Forge" "$work/Tests/ForgeTests"
cd "$root"
cp Shared/Coach.swift Shared/Exercises.swift Shared/LiveWorkout.swift Shared/WorkoutMath.swift Shared/SyncMessage.swift \
   App/Services/Nutrition.swift App/Services/Diet.swift App/Services/FoodAI.swift App/Services/Recipes.swift \
   App/Services/HevyCSV.swift App/Services/ExerciseGuide.swift \
   App/Services/ExerciseMotion.swift App/Services/ExerciseMotionData.swift "$work/Sources/Forge/"
cp Tests/*.swift "$work/Tests/ForgeTests/"
cat > "$work/Package.swift" <<'P'
// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Forge", targets: [
    .target(name: "Forge"), .testTarget(name: "ForgeTests", dependencies: ["Forge"]),
])
P
cd "$work"
swift test
