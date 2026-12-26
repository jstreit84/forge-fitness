import Foundation

enum Gear: String, CaseIterable, Identifiable {
    case dumbbells, bench, barbell, rack, kettlebell, bands, pullUpBar, dipBars, cables, machines, cardio, extras
    var id: String { rawValue }
    var label: String {
        switch self {
        case .dumbbells: return "Dumbbells"
        case .bench: return "Bench"
        case .barbell: return "Barbell"
        case .rack: return "Squat rack"
        case .kettlebell: return "Kettlebell"
        case .bands: return "Bands"
        case .pullUpBar: return "Pull-up bar"
        case .dipBars: return "Dip bars"
        case .cables: return "Cables"
        case .machines: return "Machines"
        case .cardio: return "Cardio machines"
        case .extras: return "Rope, ab wheel"
        }
    }

    static let storageKey = "gear"
    static let everything = encode(Set(allCases))
    static func encode(_ gear: Set<Gear>) -> String { gear.map(\.rawValue).sorted().joined(separator: ",") }
    static func decode(_ text: String) -> Set<Gear> { Set(text.split(separator: ",").compactMap { Gear(rawValue: String($0)) }) }
}

/// How to do one of the built-in exercises.
struct ExerciseGuide: Equatable {
    var gear: Set<Gear>
    var steps: [String]
    var watchFor: String

    static func of(_ name: String) -> ExerciseGuide? { parsed.guides[name] }

    /// Exercises for a muscle that need nothing beyond `gear`, best choices first.
    static func options(for muscle: MuscleGroup, gear: Set<Gear>) -> [ExerciseInfo] {
        parsed.order.compactMap { ExerciseLibrary.byName[$0] }
            .filter { $0.muscle == muscle && (of($0.name)?.gear.isSubset(of: gear) ?? false) }
    }

    /// A search, because no single video can be promised to stay up.
    static func videoSearch(_ name: String) -> URL? {
        var url = URLComponents(string: "https://www.youtube.com/results")
        url?.queryItems = [URLQueryItem(name: "search_query", value: "how to do \(name) proper form")]
        return url?.url
    }

    private static let parsed: (guides: [String: ExerciseGuide], order: [String]) = {
        var guides: [String: ExerciseGuide] = [:]
        var order: [String] = []
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 4 else { continue }
            order.append(parts[0])
            guides[parts[0]] = ExerciseGuide(gear: Gear.decode(parts[1]), steps: parts[2].components(separatedBy: " / "), watchFor: parts[3])
        }
        return (guides, order)
    }()

    /// name | equipment | steps | common mistake. Within a muscle, the order is the order Forge picks them in.
    private static let text = """
    Bench Press (Barbell) | barbell,bench,rack | Lie with your eyes under the bar, feet flat, and squeeze your shoulder blades together. / Grip a little wider than your shoulders and lift the bar over your chest. / Lower it to your mid-chest with your elbows at about 45 degrees. / Press back up until your arms are straight. | Don't bounce the bar off your chest. Use a spotter or safety bars when it gets heavy.
    Incline Bench Press (Dumbbell) | dumbbells,bench | Set the bench to about 30 degrees and sit back with a dumbbell on each thigh. / Kick them up to your shoulders, palms facing forward. / Press up until your arms are straight. / Lower slowly until your hands are level with your upper chest. | A bench set too steep turns this into a shoulder press.
    Chest Fly (Machine) | machines | Set the seat so the handles are level with your chest. / Sit tall with a slight bend in your elbows. / Bring the handles together in a wide arc and squeeze. / Open slowly until you feel a stretch. | Keep your elbow bend the same throughout. Don't turn it into a press.
    Bench Press (Dumbbell) | dumbbells,bench | Lie on a flat bench with the dumbbells at chest level, palms forward. / Squeeze your shoulder blades together and plant your feet. / Press up until your arms are straight. / Lower slowly to the sides of your chest. | Don't let your elbows flare straight out to the sides.
    Chest Dip | dipBars | Hold yourself up on the bars with straight arms. / Lean your chest forward slightly. / Lower until your elbows are bent to about 90 degrees. / Push back up. | Stop if the front of your shoulder hurts, and don't sink too deep.
    Chest Press (Machine) | machines | Set the seat so the handles are level with your mid-chest. / Keep your back against the pad. / Press until your arms are nearly straight. / Return slowly without letting the weights rest. | Don't let your shoulders roll forward as you press.
    Cable Fly Crossovers | cables | Set both pulleys at shoulder height and stand in the middle, one foot forward. / Start with your arms open and elbows slightly bent. / Bring your hands together in front of your chest. / Open slowly until you feel a stretch. | Move from the shoulder. Your elbow bend shouldn't change.
    Push Up | | Put your hands a little wider than your shoulders, body in a straight line. / Tighten your stomach and glutes. / Lower until your chest is just above the floor. / Push back up. | Don't let your hips sag. Do them with hands on a raised surface if they're too hard.
    Chest Fly (Dumbbell) | dumbbells,bench | Lie on a bench with the dumbbells over your chest, palms facing each other. / Bend your elbows slightly. / Open your arms until you feel a stretch in your chest. / Bring them back together in the same arc. | Go lighter than you think. Heavy flys strain the shoulders.
    Incline Bench Press (Barbell) | barbell,bench,rack | Set the bench to about 30 degrees. / Grip a little wider than your shoulders and lift the bar over your upper chest. / Lower it to just below your collarbone. / Press back up. | Keep your lower back from arching hard off the bench.
    Decline Bench Press (Barbell) | barbell,bench,rack | Lock your legs in and lie back on the decline bench. / Lift the bar over your lower chest. / Lower it under control to your lower chest. / Press back up. | Use a spotter. It's hard to escape from under the bar.
    Decline Push Up | | Put your feet on a sturdy chair or step and your hands on the floor. / Keep your body in a straight line. / Lower your chest toward the floor. / Push back up. | Don't let your lower back sag.
    Incline Push Up | | Put your hands on a sturdy table, bench or counter. / Step back until your body is in a straight line. / Lower your chest to the edge. / Push back up. | Check that the surface can't slide. A lower surface makes it harder.
    Lat Pulldown (Cable) | cables | Grip the bar wider than your shoulders and sit with your thighs under the pads. / Lean back slightly and lift your chest. / Pull the bar to your upper chest, driving your elbows down. / Let it rise slowly until your arms are straight. | Don't swing your body to move the weight.
    Seated Cable Row | cables | Sit with your feet on the plate and knees slightly bent. / Start with straight arms and a tall chest. / Pull the handle to your stomach and squeeze your shoulder blades. / Return slowly. | Keep your torso still. Don't rock back and forth.
    Dumbbell Row | dumbbells | Lean forward with one hand on a bench, chair or your thigh, back flat. / Let the dumbbell hang straight down. / Pull it toward your hip, keeping your elbow close. / Lower it slowly, then switch sides. | Don't twist your torso to lift the weight.
    Pull Up | pullUpBar | Hang from the bar, hands wider than your shoulders, palms facing away. / Pull your shoulders down and tighten your stomach. / Pull until your chin is over the bar. / Lower all the way under control. | Don't kick or swing. Loop a band under your feet if you need help.
    Bent Over Row (Barbell) | barbell | Stand with your feet hip-width apart and hinge forward with a flat back. / Hold the bar just outside your knees. / Pull it to your lower ribs. / Lower it until your arms are straight. | Don't round your back or stand up as you pull.
    Iso-Lateral Row (Machine) | machines | Set the seat so the handles are at mid-chest height. / Keep your chest on the pad. / Pull the handles back and squeeze your shoulder blades. / Return slowly. | Keep your shoulders away from your ears.
    Deadlift (Barbell) | barbell | Stand with the bar over the middle of your feet. / Bend down and grip just outside your legs, chest up and back flat. / Push the floor away and stand up, keeping the bar close. / Lower it by pushing your hips back. | Never round your lower back. If it rounds, lower the weight.
    Chin Up | pullUpBar | Hang from the bar at shoulder width, palms facing you. / Pull your shoulders down. / Pull until your chin is over the bar. / Lower all the way under control. | Don't cut the bottom short. Start each rep from straight arms.
    T Bar Row | barbell | Straddle the bar and hinge forward with a flat back. / Hold the handle with straight arms. / Pull the weight to your chest. / Lower it slowly. | Keep your back flat and your torso still.
    Inverted Row | barbell,rack | Set a bar in a rack at about waist height and lie under it. / Hang with straight arms and your body in a line. / Pull your chest to the bar. / Lower slowly. | Don't let your hips drop. Bend your knees to make it easier.
    Lat Pulldown (Band) | bands | Anchor a band securely up high and kneel facing it. / Hold the ends with your arms straight overhead. / Pull your elbows down to your sides. / Let the band rise slowly. | Check that the anchor and the band are secure before every set.
    Seated Row (Band) | bands | Sit with your legs out and the band around your feet. / Sit tall with straight arms. / Pull your hands to your ribs and squeeze your shoulder blades. / Return slowly. | Keep the band on the middle of your feet so it can't slip off.
    Straight Arm Lat Pulldown (Cable) | cables | Stand facing a high pulley and hold the bar with nearly straight arms. / Hinge forward slightly. / Sweep the bar down to your thighs. / Return slowly to eye level. | Don't bend your elbows and turn it into a pushdown.
    Superman | | Lie face down with your arms stretched out in front. / Lift your arms, chest and legs a few inches off the floor. / Hold for a second. / Lower slowly. | Look at the floor so you don't strain your neck.
    Back Extension | machines | Set the pad just below your hip bones and hook your feet in. / Cross your arms and keep your back flat. / Lower by bending at the hips. / Rise until your body is in a straight line. | Don't lean back past a straight line.
    Rack Pull | barbell,rack | Set the bar on the safety pins just below your knees. / Grip it with a flat back and chest up. / Drive your hips forward to stand. / Lower it back to the pins. | Don't lean back at the top.
    Shrug (Dumbbell) | dumbbells | Stand tall with a dumbbell in each hand. / Lift your shoulders straight up toward your ears. / Hold for a second. / Lower slowly. | Don't roll your shoulders.
    Shrug (Barbell) | barbell | Stand tall holding the bar in front of your thighs. / Lift your shoulders straight up. / Hold for a second. / Lower slowly. | Keep your arms straight. Don't pull with your elbows.
    Overhead Press (Dumbbell) | dumbbells | Hold the dumbbells at shoulder height, palms forward. / Tighten your stomach and glutes. / Press up until your arms are straight. / Lower slowly to your shoulders. | Don't arch your lower back to get the weight up.
    Lateral Raise (Dumbbell) | dumbbells | Stand with the dumbbells at your sides and a slight bend in your elbows. / Raise your arms out to the sides. / Stop at shoulder height. / Lower slowly. | Don't swing. If you have to, the weight is too heavy.
    Face Pull | cables | Set a rope at face height. / Hold the ends and step back with straight arms. / Pull toward your face, elbows high, and spread the rope apart. / Return slowly. | Keep it light. This is about control, not weight.
    Overhead Press (Barbell) | barbell,rack | Hold the bar at your collarbone, hands just outside your shoulders. / Tighten your stomach and glutes. / Press straight up, moving your head back slightly to clear the bar. / Lower it to your collarbone. | Don't lean back. Squeeze your glutes to protect your lower back.
    Rear Delt Reverse Fly (Machine) | machines | Sit facing the pad with the handles at shoulder height. / Hold them with a slight bend in your elbows. / Open your arms out and back. / Return slowly. | Don't shrug your shoulders up.
    Shoulder Press (Machine) | machines | Set the seat so the handles are at shoulder height. / Keep your back against the pad. / Press up until your arms are nearly straight. / Lower slowly. | Don't let your lower back lift off the pad.
    Pike Push Up | | Start in a push-up position and walk your feet in so your hips point up. / Bend your elbows and lower your head toward the floor. / Stop just before you touch. / Push back up. | Lower slowly, since your head leads. Keep your hips high.
    Lateral Raise (Band) | bands | Stand on the middle of the band and hold an end in each hand. / Raise your arms out to the sides. / Stop at shoulder height. / Lower slowly. | Use a light band and don't shrug.
    Band Pull Apart | bands | Hold a band in front of you at shoulder height with straight arms. / Pull your hands apart until the band touches your chest. / Squeeze your shoulder blades. / Return slowly. | Keep your ribs down. Don't lean back.
    Rear Delt Reverse Fly (Dumbbell) | dumbbells | Hinge forward with a flat back, dumbbells hanging down. / Bend your elbows slightly. / Raise your arms out to the sides. / Lower slowly. | Go light and don't jerk your body up.
    Arnold Press (Dumbbell) | dumbbells | Hold the dumbbells at your chin with your palms facing you. / Press up while turning your palms forward. / Finish with straight arms. / Reverse the turn on the way down. | Turn smoothly through the whole press.
    Lateral Raise (Cable) | cables | Stand side-on to a low pulley and hold the handle in your far hand. / Raise your arm out to the side. / Stop at shoulder height. / Lower slowly, then switch sides. | Don't lean away to move the weight.
    Front Raise (Dumbbell) | dumbbells | Hold the dumbbells in front of your thighs. / Raise one or both arms straight ahead. / Stop at shoulder height. / Lower slowly. | Don't swing or lean back.
    Upright Row (Barbell) | barbell | Hold the bar at shoulder width in front of your thighs. / Pull it up along your body, leading with your elbows. / Stop at chest height. / Lower slowly. | Stop if it pinches your shoulders. Don't pull above chest height.
    Bicep Curl (Dumbbell) | dumbbells | Stand with the dumbbells at your sides, palms forward. / Curl them up without moving your upper arms. / Squeeze at the top. / Lower all the way slowly. | Don't swing your back to lift the weight.
    Hammer Curl (Dumbbell) | dumbbells | Hold the dumbbells with your palms facing each other. / Curl up, keeping your elbows by your sides. / Squeeze at the top. / Lower slowly. | Keep your palms facing in the whole time.
    Bicep Curl (Cable) | cables | Stand facing a low pulley and hold the bar with palms up. / Keep your elbows by your sides. / Curl the bar to your chest. / Lower slowly. | Don't let your elbows drift forward.
    Incline Curl (Dumbbell) | dumbbells,bench | Sit back on a bench set to about 45 to 60 degrees. / Let your arms hang straight down. / Curl up without moving your upper arms. / Lower all the way. | Use a lighter weight than for standing curls.
    Bicep Curl (Barbell) | barbell | Hold the bar at shoulder width, palms forward. / Keep your elbows by your sides. / Curl the bar to your chest. / Lower slowly. | Don't lean back to finish the rep.
    EZ Bar Biceps Curl | barbell | Hold the angled grips of a curl bar. / Keep your elbows by your sides. / Curl the bar to your chest. / Lower slowly. | Don't rock your body.
    Preacher Curl (Barbell) | barbell,machines | Sit with your upper arms flat on the preacher pad. / Curl the bar up. / Squeeze at the top. / Lower slowly until your arms are nearly straight. | Don't drop quickly at the bottom, where your elbows are most at risk.
    Concentration Curl | dumbbells | Sit with your elbow against the inside of your thigh. / Let the dumbbell hang. / Curl it toward your shoulder. / Lower slowly, then switch sides. | Keep your upper arm still against your leg.
    Bicep Curl (Band) | bands | Stand on the middle of the band and hold an end in each hand. / Keep your elbows by your sides. / Curl your hands to your shoulders. / Lower slowly. | Stand firmly on the band so it can't slip.
    Triceps Rope Pushdown | cables | Hold the rope at a high pulley with your elbows by your sides. / Push down until your arms are straight. / Spread the rope apart at the bottom. / Return slowly. | Keep your upper arms still.
    Triceps Extension (Dumbbell) | dumbbells | Hold one dumbbell overhead with both hands. / Keep your elbows pointing forward. / Lower it behind your head. / Straighten your arms. | Don't let your elbows flare out or your back arch.
    Overhead Triceps Extension (Cable) | cables | Face away from the pulley and hold the rope behind your head. / Step forward with one foot. / Straighten your arms overhead. / Return slowly until you feel a stretch. | Keep your elbows close to your head.
    Triceps Dip | dipBars | Hold yourself up on the bars with straight arms. / Keep your torso upright. / Lower until your elbows are bent to about 90 degrees. / Push back up. | Keep your elbows pointing back, not out.
    Triceps Pushdown | cables | Hold the bar at a high pulley with your elbows by your sides. / Push down until your arms are straight. / Squeeze for a second. / Return slowly. | Don't lean your body weight over the bar.
    Bench Press - Close Grip (Barbell) | barbell,bench,rack | Lie on the bench and grip the bar at about shoulder width. / Lift it over your chest. / Lower it to your lower chest with your elbows tucked. / Press back up. | Don't grip too narrow, since it strains your wrists.
    Skullcrusher (Barbell) | barbell,bench | Lie on a bench with the bar over your chest, hands shoulder-width apart. / Keep your upper arms still. / Lower the bar toward your forehead. / Straighten your arms. | Start light and go slowly. The bar is over your face.
    Diamond Push Up | | Put your hands together under your chest, thumbs and fingers touching. / Keep your body in a straight line. / Lower your chest to your hands. / Push back up. | Drop to your knees if your hips start to sag.
    Triceps Extension (Band) | bands | Stand on one end of the band and hold the other behind your head. / Keep your elbow pointing up. / Straighten your arm overhead. / Lower slowly, then switch sides. | Stand firmly on the band so it can't snap up.
    Bench Dip | | Sit on the edge of a sturdy bench or chair with your hands beside your hips. / Slide your hips off the edge. / Bend your elbows to about 90 degrees. / Push back up. | Keep your back close to the edge, and stop if your shoulders hurt.
    Squat (Barbell) | barbell,rack | Rest the bar across your upper back and step out of the rack. / Stand with your feet shoulder-width apart, toes slightly out. / Sit down between your knees until your thighs are about level. / Push through your whole foot to stand. | Keep your knees in line with your toes and your back flat. Set the safety bars.
    Leg Press (Machine) | machines | Put your feet shoulder-width apart in the middle of the plate. / Release the safety handles. / Lower until your knees are bent to about 90 degrees. / Press back up without locking your knees. | Don't let your lower back curl off the seat.
    Bulgarian Split Squat | dumbbells,bench | Stand in front of a bench and rest one foot on it behind you. / Hold a dumbbell in each hand. / Lower until your front thigh is about level. / Push up through your front foot, then switch sides. | Keep most of your weight on the front leg.
    Goblet Squat | dumbbells | Hold a dumbbell upright against your chest. / Stand with your feet shoulder-width apart. / Sit down between your knees, chest up. / Push through your whole foot to stand. | Don't let your heels lift.
    Leg Extension (Machine) | machines | Line your knees up with the machine's pivot. / Rest the pad on your lower shins. / Straighten your legs and squeeze. / Lower slowly. | Don't kick the weight up.
    Lunge (Dumbbell) | dumbbells | Stand tall with a dumbbell in each hand. / Take a big step forward. / Lower until both knees are bent to about 90 degrees. / Push back to standing, then switch legs. | Don't let your front knee cave inward.
    Front Squat (Barbell) | barbell,rack | Rest the bar across the front of your shoulders, elbows high. / Step back with your feet shoulder-width apart. / Sit straight down, staying upright. / Push up through your whole foot. | If your elbows drop, the bar will roll forward.
    Hack Squat (Machine) | machines | Set your shoulders under the pads and your back flat. / Put your feet shoulder-width apart on the plate. / Lower until your thighs are about level. / Push back up. | Keep your heels down.
    Step Up (Dumbbell) | dumbbells,bench | Stand in front of a sturdy bench or step with a dumbbell in each hand. / Put one whole foot on it. / Push through that foot to stand up. / Lower slowly, then switch sides. | Don't push off with your back foot.
    Squat (Bodyweight) | | Stand with your feet shoulder-width apart, toes slightly out. / Reach your arms forward. / Sit down until your thighs are about level. / Push through your whole foot to stand. | Keep your heels down and your knees in line with your toes.
    Reverse Lunge | | Stand tall with your feet hip-width apart. / Take a big step back. / Lower until both knees are bent to about 90 degrees. / Push through your front foot to stand, then switch legs. | Keep your chest up and your front knee steady.
    Wall Sit | | Lean your back against a wall and walk your feet out. / Slide down until your thighs are about level. / Keep your back flat and hold. / Slide up to finish. | Keep breathing, and don't push on your thighs.
    Romanian Deadlift (Barbell) | barbell | Stand holding the bar in front of your thighs, knees slightly bent. / Push your hips back and slide the bar down your legs. / Stop when you feel a stretch behind your thighs. / Drive your hips forward to stand. | Keep your back flat. This is a hip bend, not a squat.
    Lying Leg Curl (Machine) | machines | Lie face down with the pad just above your heels. / Hold the handles and keep your hips down. / Curl your heels toward your glutes. / Lower slowly. | Don't let your hips lift off the pad.
    Seated Leg Curl (Machine) | machines | Line your knees up with the machine's pivot and lock the thigh pad. / Curl your heels down and back. / Squeeze for a second. / Return slowly. | Control the way back up.
    Romanian Deadlift (Dumbbell) | dumbbells | Stand with the dumbbells in front of your thighs, knees slightly bent. / Push your hips back and lower the weights along your legs. / Stop when you feel a stretch behind your thighs. / Drive your hips forward to stand. | Keep your back flat and the weights close.
    Good Morning (Barbell) | barbell,rack | Rest a light bar across your upper back. / Bend your knees slightly. / Push your hips back until your chest is nearly level. / Drive your hips forward to stand. | Start very light and keep your back flat.
    Hamstring Walkout | | Lie on your back with your knees bent and lift your hips. / Take small steps out with your heels. / Stop before your hips drop. / Walk your feet back in. | Keep your hips up the whole time.
    Single Leg Romanian Deadlift | | Stand on one leg with that knee slightly bent. / Push your hips back and let your other leg rise behind you. / Stop when your chest is nearly level. / Stand back up, then switch sides. | Keep your hips level. Hold a wall if you wobble.
    Hip Thrust (Barbell) | barbell,bench | Sit with your upper back against a bench and a padded bar over your hips. / Plant your feet flat, hip-width apart. / Drive your hips up until your body is level. / Squeeze, then lower slowly. | Tuck your chin and don't arch your lower back at the top.
    Hip Thrust (Machine) | machines | Sit with your back against the pad and strap in. / Plant your feet hip-width apart. / Drive your hips up and squeeze. / Lower slowly. | Push through your heels, not your toes.
    Cable Pull Through | cables | Face away from a low pulley with the rope between your legs. / Step forward and push your hips back. / Drive your hips forward to stand. / Squeeze your glutes. | Don't pull with your arms.
    Hip Abduction (Machine) | machines | Sit with the pads on the outside of your knees. / Push your knees apart. / Hold for a second. / Return slowly. | Don't let the weights slam back.
    Kettlebell Swing | kettlebell | Stand with your feet shoulder-width apart, kettlebell a foot in front of you. / Hinge at the hips and swing it back between your legs. / Snap your hips forward to swing it to chest height. / Let it fall back and repeat. | The power comes from your hips, not your arms. Keep your back flat.
    Sumo Deadlift (Barbell) | barbell | Stand with your feet wide and toes out, bar over the middle of your feet. / Grip inside your knees, chest up. / Push the floor away and stand. / Lower it under control. | Keep your knees in line with your toes and your back flat.
    Single Leg Glute Bridge | | Lie on your back with one foot flat and the other leg straight. / Push through your heel to lift your hips. / Squeeze at the top. / Lower slowly, then switch sides. | Keep your hips level.
    Glute Bridge | | Lie on your back with your knees bent and feet flat. / Push through your heels to lift your hips. / Squeeze your glutes at the top. / Lower slowly. | Don't arch your lower back at the top.
    Standing Calf Raise (Machine) | machines | Put the balls of your feet on the platform and your shoulders under the pads. / Let your heels drop to feel a stretch. / Rise as high as you can. / Lower slowly. | Don't bounce at the bottom.
    Seated Calf Raise | machines | Sit with the pad on your lower thighs and the balls of your feet on the platform. / Let your heels drop. / Rise as high as you can. / Lower slowly. | Pause at the top of each rep.
    Calf Press (Machine) | machines | Sit in a leg press with the balls of your feet on the bottom edge of the plate. / Keep your legs nearly straight. / Push the plate away with your toes. / Return slowly. | Keep the safety stops in place in case your feet slip.
    Standing Calf Raise | | Stand with the balls of your feet on the edge of a step, holding something steady. / Let your heels drop. / Rise as high as you can. / Lower slowly. | Go slowly. One leg at a time makes it harder.
    Cable Crunch | cables | Kneel facing a high pulley with the rope beside your head. / Curl your ribs down toward your hips. / Squeeze your stomach. / Return slowly. | Bend your back, not your hips.
    Plank | | Rest on your forearms with your elbows under your shoulders. / Lift your body into a straight line. / Tighten your stomach and glutes. / Hold and keep breathing. | Stop when your hips start to sag.
    Hanging Leg Raise | pullUpBar | Hang from the bar with straight arms. / Tighten your stomach. / Raise your legs until they are level. / Lower slowly. | Don't swing. Bend your knees to make it easier.
    Dead Bug | | Lie on your back, arms up and knees bent over your hips. / Press your lower back into the floor. / Lower one arm and the opposite leg. / Return, then switch sides. | Only go as low as you can with your back flat.
    Side Plank | | Lie on your side with your elbow under your shoulder. / Lift your hips into a straight line. / Hold and keep breathing. / Repeat on the other side. | Don't let your hips drop or roll.
    Ab Wheel | extras | Kneel with the wheel under your shoulders. / Tighten your stomach and roll forward. / Stop before your back arches. / Pull back to the start. | Start with short rolls. Don't let your lower back sag.
    Bird Dog | | Start on your hands and knees. / Stretch out one arm and the opposite leg. / Hold for a second. / Return, then switch sides. | Keep your hips level.
    Crunch | | Lie on your back with your knees bent. / Curl your shoulders off the floor. / Squeeze your stomach. / Lower slowly. | Don't pull on your neck.
    Russian Twist (Weighted) | dumbbells | Sit with your knees bent and lean back slightly. / Hold a dumbbell at your chest. / Turn your torso to one side, then the other. / Keep your chest up. | Turn slowly and don't round your back.
    Sit Up | | Lie on your back with your knees bent and feet flat. / Cross your arms on your chest. / Sit all the way up. / Lower slowly. | Skip these if they hurt your back. Dead bugs are gentler.
    Treadmill | cardio | Clip on the safety key. / Start with a few minutes of easy walking. / Raise the speed or incline to a pace you can hold. / Slow down for a few minutes at the end. | Don't lean on the handrails.
    Cycling | cardio | Set the seat so your knee is slightly bent at the bottom. / Start easy for a few minutes. / Pedal at a steady pace. / Slow down for a few minutes at the end. | A seat that's too low can hurt your knees.
    Rowing Machine | cardio | Strap in your feet and hold the handle with straight arms. / Push with your legs first. / Lean back slightly, then pull to your ribs. / Reverse: arms, body, then legs. | Don't pull with your arms before your legs are done.
    Elliptical Trainer | cardio | Step on and hold the handles. / Start easy for a few minutes. / Keep a smooth, steady pace. / Slow down for a few minutes at the end. | Stand tall. Don't lean on the handles.
    Stair Machine | cardio | Step on and start slowly. / Stand tall with your whole foot on each step. / Keep a steady pace. / Slow down for a few minutes at the end. | Don't hold yourself up on the rails.
    Jumping Jack | | Stand with your feet together and arms at your sides. / Jump your feet apart as your arms go up. / Jump back to the start. / Keep a steady rhythm. | Land softly. Step out to the side if jumping hurts.
    Mountain Climber | | Start at the top of a push-up. / Bring one knee toward your chest. / Switch legs quickly. / Keep a steady rhythm. | Don't let your hips rise up.
    Jump Rope | extras | Hold the handles at hip height. / Turn the rope with your wrists. / Jump just high enough to clear it. / Land softly on the balls of your feet. | Keep your jumps small and your elbows in.
    Farmers Walk | dumbbells | Pick up a heavy dumbbell in each hand with a flat back. / Stand tall with your shoulders back. / Walk with short, steady steps. / Set the weights down by bending your knees. | Don't lean or shrug.
    Stretching | | Warm up for a few minutes first. / Ease into each stretch until you feel mild tension. / Hold for 20 to 30 seconds and breathe. / Ease out slowly. | Don't bounce or push into pain.
    """
}

/// Puts together a workout from the muscles and equipment someone picks.
enum WorkoutBuilder {
    /// Takes turns between the muscles so each gets its best choices first.
    static func build(muscles: [MuscleGroup], gear: Set<Gear>) -> [ExerciseInfo] {
        let options = muscles.map { ExerciseGuide.options(for: $0, gear: gear) }
        let limit = muscles.count == 1 ? 4 : max(6, muscles.count)
        var result: [ExerciseInfo] = []
        for round in 0..<(options.map(\.count).max() ?? 0) {
            for list in options where round < list.count && result.count < limit { result.append(list[round]) }
        }
        return result
    }

    /// The next choice for the same muscle that isn't already in the workout.
    static func swap(_ info: ExerciseInfo, in workout: [ExerciseInfo], gear: Set<Gear>) -> ExerciseInfo? {
        let options = ExerciseGuide.options(for: info.muscle, gear: gear)
        guard let i = options.firstIndex(of: info) else { return nil }
        return (options[(i + 1)...] + options[..<i]).first { !workout.contains($0) }
    }

    static func plan(_ info: ExerciseInfo) -> LiveExercise {
        let isCardio = info.muscle == .cardio || info.muscle == .other
        return LiveExercise(info: info, restSeconds: info.isIsolation || info.mode == .timed ? 75 : 120,
                            sets: (0..<(isCardio ? 1 : 3)).map { _ in LiveSet() })
    }

    /// "3 sets of 6-10 reps"
    static func summary(_ info: ExerciseInfo, goal: TrainingGoal) -> String {
        switch info.mode {
        case .timed: return info.muscle == .cardio ? "10 to 20 minutes" : "3 sets of 20 to 45 seconds"
        case .bodyweight: return "3 sets, stopping 1 or 2 reps before you can't"
        case .weightReps:
            let range = goal.repRange(for: info)
            return "3 sets of \(range.lowerBound) to \(range.upperBound) reps"
        }
    }
}
