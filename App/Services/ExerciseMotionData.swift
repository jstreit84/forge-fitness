/// The poses behind the exercise animations. Read by `ExerciseMotion`, which explains the format.
enum ExerciseMotionData {
    static let text = """
    @bench | side | p=10,51 t=-90 f=48,4 e=1,-1 h=-28,68 ; h=-38,106 | bench=-68,24,42
    @incline | side | p=0,52 t=-60 f=42,4 e=1,-1 h=-24,92 ; h=-38,131 | pad=-12,42,20,42 pad=-14,46,-62,74 post=4,42,4,0 post=-44,62,-44,0
    @flyseat | front | p=0,50 w=14 f=14,4 h=70,100 e=1,-1 ; m=0.42 h=3,98 | pad=-16,42,16,42 post=0,42,0,0 behind=0,48,0,112
    @flystand | front | p=0,87.9 f=14,4 h=70,132 e=1,-1 ; m=0.42 h=3,126 |
    @flyabove | above | p=0,60 w=30 z=20 f=16,14 h=70,110 e=1,-1 ; m=0.42 h=3,106 | behind=0,50,0,132
    @dip | side | p=0,96 t=8 q=0 s=-70 h=5,90 e=-1,0.3 o=-70 ; p=-14,70 t=25 q=10 s=-80 | post=-28,90,34,90 post=-24,90,-24,0 post=30,90,30,0
    @pressseat | side | p=0,50 t=-5 f=40,4 e=-1,-1 h=22,94 ; h=50,98 | pad=-14,41,20,41 post=0,41,0,0 pad=-17,48,-21,106
    @pushup | side | p=-7,41 t=70 f=-86,12 o=-75 h=42,3 e=-1,1 ; p=-2,18 t=87 |
    @row | side | p=-12,78 t=70 f=0,4 h=34,40 e=-1,1 ; h=12,74 |
    @pulldown | front | p=0,50 w=14 f=14,4 h=40,149 e=1,-1 ; h=32,108 | pad=-16,42,16,42 post=0,42,0,0
    @cablerow | side | p=0,30 t=10 f=70,20 o=70 h=56,72 e=-1,-0.3 ; t=-4 h=14,58 | bench=-24,20,20 post=78,36,84,0
    @pullup | front | p=0,92 q=0 s=0 h=34,196 e=1,-1 ; p=0,136 | post=-70,196,70,196
    @deadlift | side | p=-32,50 t=55 f=0,4 h=7,24 ; p=0,87.9 t=0 h=7,82 |
    @hinge | side | p=0,87.9 t=0 f=0,4 h=8,82 ; p=-26,80 t=72 h=14,41 |
    @shrug | front | p=0,87.9 f=12,4 u=6 r=3 ; g=8 |
    @press | front | p=0,87.9 f=12,4 h=34,146 e=1,-1 ; h=24,191 |
    @lateral | front | p=0,87.9 f=12,4 u=8 r=4 ; u=88 r=82 |
    @curl | side | p=0,87.9 f=0,4 u=0 r=8 ; u=10 r=142 |
    @pushdown | side | p=0,86 t=10 f=0,4 u=2 r=105 ; r=10 |
    @overext | side | p=0,87.9 f=0,4 u=168 r=302 ; u=174 r=184 |
    @squat | side | p=0,87.9 t=4 f=0,4 h=-2,138 ; p=-28,45 t=38 h=-3,86 |
    @lunge | side | p=0,87.9 f=0,4 u=0 r=4 k2=0.3,-1 ; p=4,46 t=4 f=46,4 f2=-38,13 o2=-55 |
    @bridge | side | p=-4,10 t=-90 f=36,4 k=0,1 u=88 r=90 ; p=-11,35 t=-120 |
    @thrust | side | p=-2,22 t=-56 f=42,4 k=0,1 h=2,32 e=0,1 ; p=5,50 t=-90 h=4,61 | bench=-84,-30,40
    @seated | side | p=0,60 t=-6 q=90 s=5 h=-2,52 | pad=-16,51,30,51 post=6,51,6,0 pad=-17,58,-22,116
    @calf | side | p=-1,91 t=0 f=-1,9 o=20 ; p=2,106 f=2,24 o=-45 | step=4,34,9
    @run | side | p=0,85 t=8 f=28,6 f2=-34,24 o2=-50 u=-40 r=40 u2=35 r2=115 ; f=-34,24 o=-50 f2=28,6 o2=0 u=35 r=115 u2=-40 r2=40 |

    Bench Press (Barbell) | @bench | | bb
    Incline Bench Press (Dumbbell) | @incline | | db
    Chest Fly (Machine) | @flyseat | | grip
    Bench Press (Dumbbell) | @bench | | db
    Chest Dip | @dip | |
    Chest Press (Machine) | @pressseat | | arm=44,160 grip
    Cable Fly Crossovers | @flystand | | cable=100,140 grip
    Push Up | @pushup | |
    Chest Fly (Dumbbell) | @flyabove | | db
    Incline Bench Press (Barbell) | @incline | | bb
    Decline Bench Press (Barbell) | side | p=10,62 t=-105 f=58,46 k=0,1 e=1,-1 h=-26,66 ; h=-36,104 | pad=26,57,-62,34 post=16,54,16,0 post=-48,38,-48,0 roll bb
    Decline Push Up | side | p=-4,55 t=84 f=-88,47 o=-75 h=45,4 e=-1,1 ; p=-5,32 t=100 | bench=-110,-70,34
    Incline Push Up | side | p=10,69 t=47 f=-51,12 o=-60 h=56,48 e=-1,1 ; p=27,43 t=68 | bench=44,96,42
    Lat Pulldown (Cable) | @pulldown | | cablec=0,200 bar
    Seated Cable Row | @cablerow | | cable=108,60 grip
    Dumbbell Row | side | p=-10,80 t=75 f=-4,4 f2=-32,4 h=38,38 h2=46,48 e=-1,1 ; h=8,78 | bench=24,92,42 dh1
    Pull Up | @pullup | |
    Bent Over Row (Barbell) | @row | | bb
    Iso-Lateral Row (Machine) | side | p=-12,50 t=6 f=30,4 h=48,92 e=-1,-0.4 ; h=8,84 | pad=-26,41,6,41 post=-10,41,-10,0 pad=8,68,10,100 post=10,68,40,0 arm=70,10 grip
    Deadlift (Barbell) | @deadlift | | bb
    Chin Up | @pullup | h=17,196 m=1 ; h=17,196 m=0.62 p=0,130 |
    T Bar Row | @row | | arm=-86,6 bb
    Inverted Row | side | p=19,21 t=-80 f=102,7 o=80 h=-20,85 e=1,-1 ; p=29,48 t=-61 | dot=-20,85 post=-20,85,-20,0
    Lat Pulldown (Band) | front | p=0,46 w=41 z=3 f=12,4 h=26,151 e=1,-1 ; h=28,104 | band=0,205
    Seated Row (Band) | side | p=0,11 t=4 f=82,8 o=80 h=56,48 e=-1,-0.3 ; t=-4 h=8,42 | bandf
    Straight Arm Lat Pulldown (Cable) | side | p=-6,86 t=22 f=0,4 u=112 r=108 ; u=8 r=14 | cable=84,196 grip
    Superman | side | p=0,10 t=90 u=92 r=90 q=-90 s=-90 o=180 ; t=68 u=112 r=114 q=-110 s=-104 |
    Back Extension | side | p=0,72 t=128 f=-60,14 u=-118 r=37 ; t=47 u=-37 r=118 | pad=-24,52,2,60 post=-10,56,-10,0 roll
    Rack Pull | side | p=-22,68 t=42 f=0,4 h=9,50 ; p=0,87.9 t=0 h=8,82 | post=-16,29,34,29 post=30,29,30,0 bb
    Shrug (Dumbbell) | @shrug | | db
    Shrug (Barbell) | @shrug | | bb
    Overhead Press (Dumbbell) | @press | | db
    Lateral Raise (Dumbbell) | @lateral | | db
    Face Pull | side | p=0,87.9 t=-4 f=6,4 f2=-14,4 h=52,142 e=-1,0.4 ; h=14,148 | cable=104,150 grip
    Overhead Press (Barbell) | @press | | bb
    Rear Delt Reverse Fly (Machine) | front | p=0,50 w=14 f=14,4 m=0.42 h=10,98 e=1,-1 ; m=1 h=70,102 | pad=-16,42,16,42 post=0,42,0,0 behind=0,48,0,106 grip
    Shoulder Press (Machine) | front | p=0,50 w=14 f=14,4 h=34,108 e=1,-1 ; h=26,154 | pad=-16,42,16,42 post=0,42,0,0 behind=0,48,0,112 arm=62,60 grip
    Pike Push Up | side | p=5,88 t=130 f=-28,12 o=-50 h=58,3 e=-1,1 ; p=16,76 t=146 |
    Lateral Raise (Band) | @lateral | | bandf
    Band Pull Apart | front | p=0,87.9 f=12,4 m=0.42 h=18,122 e=1,-1 ; m=1 h=72,132 | bandh
    Rear Delt Reverse Fly (Dumbbell) | front | p=0,84 y=0.4 f=12,4 u=2 r=0 ; u=84 r=80 | db
    Arnold Press (Dumbbell) | front | p=0,87.9 f=12,4 h=12,142 e=1,-1 ; h=24,191 | db
    Lateral Raise (Cable) | @lateral | u2=6 r2=4 | cable1=-90,8 grip1
    Front Raise (Dumbbell) | side | p=0,87.9 f=0,4 u=6 r=6 ; u=88 r=90 | db
    Upright Row (Barbell) | front | p=0,87.9 f=12,4 h=12,82 e=1,1 ; h=12,124 | bb
    Bicep Curl (Dumbbell) | @curl | | db
    Hammer Curl (Dumbbell) | @curl | | dh
    Bicep Curl (Cable) | @curl | | cable=70,8 grip
    Incline Curl (Dumbbell) | side | p=0,52 t=-42 f=42,4 u=0 r=4 ; r=138 | pad=-12,42,20,42 pad=-15,46,-50,86 post=4,42,4,0 db
    Bicep Curl (Barbell) | @curl | | bb
    EZ Bar Biceps Curl | @curl | | bbs
    Preacher Curl (Barbell) | side | p=-16,50 t=12 f=22,4 u=48 r=54 ; r=162 | pad=-30,41,2,41 post=-14,41,-14,0 pad=2,86,32,60 post=18,72,18,0 bbs
    Concentration Curl | side | p=0,50 t=42 f=42,4 u=6 r=4 u2=30 r2=20 ; r=132 | bench=-36,16,41 db1
    Bicep Curl (Band) | @curl | | bandf
    Triceps Rope Pushdown | @pushdown | | cable=54,198 grip
    Triceps Extension (Dumbbell) | @overext | | db1
    Overhead Triceps Extension (Cable) | @overext | t=10 f=14,4 f2=-14,4 | cable=-96,120 grip
    Triceps Dip | side | p=0,95 t=3 q=0 s=-70 o=-70 h=4,90 e=-1,0.3 ; p=-4,66 t=9 | post=-28,90,34,90 post=-24,90,-24,0 post=30,90,30,0
    Triceps Pushdown | @pushdown | | cable=54,198 bbar
    Bench Press - Close Grip (Barbell) | @bench | | bb
    Skullcrusher (Barbell) | side | p=10,51 t=-90 f=48,4 u=184 r=292 ; u=182 r=180 | bench=-68,24,42 bbs
    Diamond Push Up | side | p=-7,41 t=70 f=-86,12 o=-75 h=34,3 e=-1,1 ; p=-2,18 t=87 |
    Triceps Extension (Band) | @overext | u2=0 r2=6 | bandf1
    Bench Dip | side | p=0,48 t=-3 f=72,5 h=-17,46 e=-1,1 ; p=4,22 t=2 | bench=-70,-12,42
    Squat (Barbell) | @squat | | bback
    Leg Press (Machine) | side | p=0,28 t=-52 f=33,60 k=-1,1 o=135 h=10,24 ; f=56,84 | pad=-10,18,16,18 pad=-10,20,-52,54 post=2,18,2,0 post=-30,36,-30,0 post=24,24,96,96 sled
    Bulgarian Split Squat | side | p=0,82 t=6 f=22,4 f2=-44,50 o2=-60 k2=0.3,-1 u=0 r=2 ; p=-4,48 t=14 | bench=-86,-36,42 dh
    Goblet Squat | side | p=0,87.9 t=2 f=0,4 h=16,120 e=0,-1 ; p=-26,45 t=26 h=14,76 | db1
    Leg Extension (Machine) | @seated | o=5 ; s=84 o=80 | roll
    Lunge (Dumbbell) | @lunge | | dh
    Front Squat (Barbell) | side | p=0,87.9 t=2 f=0,4 h=11,138 e=1,-0.2 ; p=-22,44 t=23 h=9,92 | bb
    Hack Squat (Machine) | side | p=-7,78 t=-35 f=40,11 o=30 h=-26,119 e=1,-1 ; p=14,48 h=-5,89 | post=-72,146,28,4 post=28,2,62,22 back
    Step Up (Dumbbell) | side | p=-8,84 t=12 f=26,45 f2=-12,4 u=0 r=2 ; p=26,128 t=0 f2=20,45 | bench=8,70,40 dh
    Squat (Bodyweight) | side | p=0,87.9 t=2 f=0,4 u=20 r=24 ; p=-28,45 t=34 u=86 r=90 |
    Reverse Lunge | side | p=0,87.9 f=0,4 u=10 r=70 k2=0.3,-1 ; p=-38,47 t=6 f2=-82,13 o2=-55 |
    Wall Sit | side | p=-20,46 t=0 f=22,4 u=14 r=64 | wall=-33
    Romanian Deadlift (Barbell) | @hinge | | bb
    Lying Leg Curl (Machine) | side | p=10,52 t=90 q=-90 s=-90 o=-90 h=74,40 ; s=-190 o=-190 | bench=-24,76,42 roll
    Seated Leg Curl (Machine) | @seated | s=80 o=80 ; s=-8 o=-5 | roll
    Romanian Deadlift (Dumbbell) | @hinge | | db
    Good Morning (Barbell) | side | p=0,87.9 t=2 f=0,4 h=-3,138 ; p=-28,80 t=70 h=17,102 | bback
    Hamstring Walkout | side | p=-8,35 t=-120 f=30,5 k=0,1 u=88 r=90 ; p=-4,24 t=-106 f=74,6 |
    Single Leg Romanian Deadlift | side | p=0,87.9 t=0 f=0,4 u=2 r=2 ; p=-10,83 t=76 f2=-91,99 o2=-100 u=2 |
    Hip Thrust (Barbell) | @thrust | | bhip
    Hip Thrust (Machine) | @thrust | | rollp
    Cable Pull Through | side | p=-28,78 t=65 f=0,4 h=-15,56 ; p=0,87.9 t=-2 h=10,83 | cable=-100,14 grip
    Hip Abduction (Machine) | front | p=0,50 w=16 z=30 q=15 s=-4 h=24,56 e=1,0 ; w=28 z=40 q=80 s=4 | pad=-18,42,18,42 post=0,42,0,0 behind=0,48,0,112 rollk
    Kettlebell Swing | side | p=-26,74 t=62 f=0,4 u=-38 r=-42 ; p=0,87.9 t=-3 u=76 r=80 | kb
    Sumo Deadlift (Barbell) | front | p=0,42 y=0.75 f=36,4 h=12,24 ; p=0,82 y=1 h=12,78 | bb
    Single Leg Glute Bridge | side | p=-4,10 t=-90 f=36,4 f2=66,56 o2=100 k=0,1 u=88 r=90 ; p=-11,35 t=-120 f2=62,75 |
    Glute Bridge | @bridge | |
    Standing Calf Raise (Machine) | @calf | u=70 r=170 | shoulder=-80,150
    Seated Calf Raise | side | p=-6,50 t=0 f=30,8 o=15 h=30,60 ; f=33,21 o=-40 h=32,66 | pad=-22,41,10,41 post=-6,41,-6,0 step=38,70,8 rollk
    Calf Press (Machine) | side | p=0,28 t=-52 f=56,84 k=-1,1 o=135 h=10,24 ; o=98 | pad=-10,18,16,18 pad=-10,20,-52,54 post=2,18,2,0 post=-30,36,-30,0 post=24,24,106,106 sled
    Standing Calf Raise | @calf | h=46,122 | wall=52
    Cable Crunch | side | p=0,46 t=8 c=8 q=0 s=-90 o=180 u=112 r=196 ; p=-6,44 q=-8 t=42 c=48 u=40 r=124 | cable=66,190 grip
    Plank | side | p=-9,25 t=81 f=-92,12 o=-75 u=0 r=90 |
    Hanging Leg Raise | side | p=0,92 u=180 r=180 q=0 s=0 o=-50 ; q=88 s=84 o=60 | dot=0,199
    Dead Bug | side | p=0,11 t=-90 u=180 r=180 q=180 s=90 u2=180 r2=180 q2=180 s2=90 o=90 o2=90 ; u=262 r=266 q2=97 s2=93 |
    Side Plank | front2 | p=9,23 t=-80 f=92,9 u=0 r=90 u2=180 r2=180 o=50 |
    Ab Wheel | side | p=-10,45 t=65 q=-14 s=-90 o=180 h=40,14 ; p=15,28 t=88 q=-56 h=116,14 | wheel
    Bird Dog | side | p=-20,46 t=78 q=0 s=-90 o=180 u=0 r=0 u2=0 r2=0 q2=0 s2=-90 o2=180 ; u=98 r=96 q2=-96 s2=-92 |
    Crunch | side | p=0,10 t=-90 c=0 f=38,4 k=0,1 u=180 r=323 ; c=38 u=142 r=285 |
    Russian Twist (Weighted) | front | p=0,13 w=30 q=150 z=32 s=8 h=-34,42 h2=-36,42 e=1,-1 e2=-1,-1 ; h=36,42 h2=34,42 | db1
    Sit Up | side | p=0,10 t=-90 f=38,4 k=0,1 u=100 r=255 ; t=-4 u=14 r=169 |
    Treadmill | @run | | pad=-70,-1,70,-1 post=62,0,76,112 post=48,108,78,114
    Cycling | loop | p=-20,86 t=36 h=46,100 f=21,31 f2=-11,31 ; f=5,15 f2=5,47 ; f=-11,31 f2=21,31 ; f=5,47 f2=5,15 | pad=-36,76,-8,76 post=-22,76,-6,30 post=5,30,44,60 post=44,0,48,100 post=-22,0,5,30 ring=5,30,18
    Rowing Machine | side | p=4,24 t=22 f=46,20 o=60 h=76,52 e=-1,-0.3 ; p=-36,24 t=-14 h=-28,60 | pad=-60,12,40,12 post=-54,12,-54,0 post=60,0,60,36 cable=100,46 grip
    Elliptical Trainer | side | p=0,94 f=22,13 f2=-22,17 h=40,126 h2=16,122 ; f=-22,17 f2=22,13 h=16,122 h2=40,126 | arm=34,40 arm2=34,40 post=34,40,34,0 ped
    Stair Machine | side | p=0,92 t=8 f=20,38 f2=6,12 h=44,106 ; f=20,12 f2=6,38 | post=44,106,60,0 ped
    Jumping Jack | front | p=0,87.9 f=6,4 u=6 r=4 ; p=0,83 f=34,4 u=158 r=164 |
    Mountain Climber | side | p=-7,42 t=70 f=-86,12 o=-75 h=42,3 f2=-14,16 o2=-60 ; f=-14,16 o=-60 f2=-86,12 o2=-75 |
    Jump Rope | front | p=0,87.9 f=6,4 h=36,88 e=1,-1 j=205 ; p=0,99 f=6,16 h=36,100 j=2 | jrope
    Farmers Walk | side | p=0,85 f=22,4 f2=-24,13 o2=-40 u=0 r=2 ; f=-24,13 o=-40 f2=22,4 o2=0 | dh
    Stretching | side | p=0,11 t=6 f=82,8 o=80 u=40 r=50 ; t=48 u=66 r=74 |
    """
}
