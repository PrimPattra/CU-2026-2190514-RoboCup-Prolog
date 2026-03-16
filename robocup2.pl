:- use_module(library(random)).
% ==========================================
% ELEMENTARY ROBOCUP SIMULATION IN PROLOG
% ==========================================

% make them dynamic
:- dynamic ball/1.
:- dynamic player/4.
:- dynamic zone/6.
:- dynamic team_role/2.
:- dynamic substitutions/2.

substitutions(team1, 0).
substitutions(team2, 0).

% --- STATIC ENVIRONMENT SETUP ---

% Define the soccer field dimensions (Width: 100, Height: 70)
field(size(100, 70)).

% Define the ball initial position
ball(position(50, 35)).

team_role(team1, attack).
team_role(team2, defend).

% Define zone
% zone(team1, goalkeeper, 0, 5, 30, 40).
zone(team1, forward1, 25, 100, 0, 70). 
zone(team1, forward2, 25, 100, 0, 70). 
zone(team1, defender1, 0, 70, 0, 70).
zone(team1, defender2, 0, 70, 0, 70).


% zone(team2, goalkeeper, 95, 100, 30, 40). 
zone(team2, forward1, 0, 75, 0, 70). 
zone(team2, forward2, 0, 75, 0, 70).
zone(team2, defender1, 30, 100, 0, 70).
zone(team2, defender2, 30, 100, 0, 70).

% If player is more than 20 units from ball -they are resting
is_resting(Team, Role) :-
    player(Team, Role, position(X, Y), _),
    ball(position(BX, BY)),
    abs(X - BX) > 20;
    abs(Y - BY) > 20.

% Succeeds -position is within the allowed zone 
within_zone(Team, Role, X, Y) :-
    zone(Team, Role, MinX, MaxX, MinY, MaxY),
    X >= MinX, X =< MaxX,
    Y >= MinY, Y =< MaxY.

% --- TEAM 1 [ATTACK] (Starting on the left side) ---
player(team1, goalkeeper, position(2, 35), stamina(100)).
player(team1, defender1, position(24, 35), stamina(100)).
player(team1, defender2, position(38, 22), stamina(100)).
player(team1, forward1, position(38, 47), stamina(100)).
player(team1, forward2, position(50, 35), stamina(100)).


% --- TEAM 2 [DEFEND] (Starting on the right side) ---
player(team2, goalkeeper, position(98, 35), stamina(100)).
player(team2, defender1, position(84, 47), stamina(100)).
player(team2, defender2, position(84, 23), stamina(100)).
player(team2, forward1, position(68, 47), stamina(100)).
player(team2, forward2, position(68, 23), stamina(100)).

% substitutions
max_substitutions(2).

handle_substitution(Team, Role) :-
    player(Team, Role, position(X, Y), stamina(0)),
    substitutions(Team, Count),
    max_substitutions(Max),
    Count < Max, !,
    NewCount is Count + 1,
    retract(player(Team, Role, position(X, Y), stamina(0))),
    assertz(player(Team, Role, position(X, Y), stamina(100))),
    retract(substitutions(Team, Count)),
    assertz(substitutions(Team, NewCount)),
    format('SUBSTITUTION: ~w ~w replaced (Subs: ~w/~w)~n',
           [Team, Role, NewCount, Max]).

handle_substitution(Team, Role) :-
    player(Team, Role, _, stamina(0)),
    substitutions(Team, Count),
    max_substitutions(Max),
    Count >= Max, !,
    format('~w ~w exhausted — no subs left!~n', [Team, Role]).

handle_substitution(Team, Role) :-
    player(Team, Role, _, stamina(S)),
    S > 0, !.

check_substitutions :-
    handle_substitution(team1, goalkeeper),
    handle_substitution(team1, defender1),
    handle_substitution(team1, defender2),
    handle_substitution(team1, forward1),
    handle_substitution(team1, forward2),
    handle_substitution(team2, goalkeeper),
    handle_substitution(team2, defender1),
    handle_substitution(team2, defender2),
    handle_substitution(team2, forward1),
    handle_substitution(team2, forward2).

% --- GOAL POSITIONS ---

% --- GOAL AREAS (box instead of single point) ---
% goal_area(Team, MinX, MaxX, MinY, MaxY)
goal_area(team1, 98, 100, 30, 40). % right side goal box
goal_area(team2, 0, 2, 30, 40). % left side goal box

% Check if ball is inside a goal box
ball_in_goal(Team) :-
    ball(position(BX, BY)),
    goal_area(Team, MinX, MaxX, MinY, MaxY),
    BX >= MinX,
    BX =< MaxX,
    BY >= MinY,
    BY =< MaxY.

% --- CHECK GOAL & SWAP ROLES ---
check_goal :-
    ball_in_goal(Team),
    format('===================================================~n'),
    format('~w SCORES! Swapping Formations...~n', [Team]),
    format('===================================================~n'),
    retract(ball(_)),
    assertz(ball(position(50,35))),
    swap_roles, % เรียกสลับ Role
    !.
check_goal :- true.

% --- Role-based Stamina Recovery ---
recovery_rate(goalkeeper, 10).
recovery_rate(defender1, 5).
recovery_rate(defender2, 5).
recovery_rate(forward1, 2).
recovery_rate(forward2, 2).

% Recover stamina for a player who is below max
recover_stamina(Team, Role) :-
    is_resting(Team,Role),
    player(Team, Role, position(X, Y), stamina(S)),
    recovery_rate(Role, R),
    S < 100,                    % only recover if not already full
    NewS is min(100, S + R),    % cap recovery at 100
    retract(player(Team, Role, position(X, Y), stamina(S))),
    assertz(player(Team, Role, position(X, Y), stamina(NewS))),
    format('~w ~w recovers stamina to ~w~n', [Team, Role, NewS]).

% Fallback: player already at full stamina — do nothing
recover_stamina(Team, Role) :-
    player(Team, Role, _, stamina(100)).

% New fallback — player is active, no recovery
recover_stamina(Team, Role) :-
    \+ is_resting(Team, Role),
    player(Team, Role, _, stamina(_)),
    format('~w ~w is active — no stamina recovery~n', [Team, Role]).

% Find next available sub number for this team+role

% --- MOVEMENT LOGIC ---

% Helper function to normalize movement (1 step at a time)
sign(X, 1) :- X > 0.
sign(X, -1) :- X < 0.
sign(X, 0) :- X =:= 0.

free(Team, Role, X, Y) :-
    within_zone(Team, Role, X, Y),
    \+ occupied(X, Y, Team, Role).

% --------- TRY MOVE LOGIC -------------------
% ลองเดินไปในทิศทางหลักที่อยากไปก่อน (ไปได้ทั้ง X และ Y)
try_move(Team, Role, X, Y, DX, DY, NewX, NewY) :-
    DX \= 0, DY \= 0, 
    NX is X + DX,
    NY is Y + DY,
    free(Team, Role, NX, NY),
    NewX = NX,
    NewY = NY, !.

% ถ้าทิศทางหลักไปไม่ได้ หรือเดินได้แค่แกนเดียว ให้ลองเดินเฉพาะแกน X
try_move(Team, Role, X, Y, DX, _, NewX, NewY) :-
    DX \= 0,
    NX is X + DX, NY is Y,
    free(Team, Role, NX, NY),
    NewX = NX, NewY = NY, !.

% ถ้าแกน X ก็ยังไปไม่ได้ ให้ลองเดินเฉพาะแกน Y
try_move(Team, Role, X, Y, _, DY, NewX, NewY) :-
    DY \= 0,
    NX is X, NY is Y + DY,
    free(Team, Role, NX, NY),
    NewX = NX, NewY = NY, !.

occupied(X,Y,Team,Role) :-
    player(OtherTeam, OtherRole, position(X,Y), _),
    (OtherTeam \= Team ; OtherRole \= Role).


% --- GOALKEEPER SPECIFIC MOVEMENT (Y-Axis Only) ---
goalkeeper_track_ball(Team) :-
    player(Team, goalkeeper, position(X, Y), stamina(S)),
    S > 0,
    ball(position(_, BY)), % ดึงมาแค่ตำแหน่ง Y ของลูกบอล
    
    YDiff is BY - Y,
    
    ( YDiff =:= 0 -> 
        % ถ้าตำแหน่ง Y ตรงกับบอลแล้ว ก็ยืนรอรับบอลที่เดิม (ไม่เสีย Stamina)
        format('~w goalkeeper is perfectly aligned with the ball at (~w, ~w)~n', [Team, X, Y])
    ; 
        % ถ้ายังไม่ตรง ให้สไลด์ขึ้นหรือลง (หาทิศทาง DY)
        sign(YDiff, DY),
        NewY is Y + DY,
        
        (try_move(Team, goalkeeper, X, Y, 0, DY, NewX, NewY)
        ->  % ทางสะดวก ขยับตามแกน Y ได้เลย (แกน X อยู่ที่เดิม)
            NewS is S - 1,
            retract(player(Team, goalkeeper, position(X, Y), stamina(S))),
            assertz(player(Team, goalkeeper, position(X, NewY), stamina(NewS))),
            format('~w goalkeeper slides to (~w, ~w) to guard the goal (Stamina: ~w)~n', [Team, X, NewY, NewS])
        ;   % ถ้าติดขอบ Zone หรือมีคนบัง ก็ยืนที่เดิม
            format('~w goalkeeper holds position at (~w, ~w)~n', [Team, X, Y])
        )
    ).

% กรณี Stamina หมด
goalkeeper_track_ball(Team) :-
    player(Team, goalkeeper, _, stamina(0)),
    format('~w goalkeeper is too tired to move!~n', [Team]).


% 1. Move a player towards the ball (If they have stamina > 0)
move_towards_ball(Team, Role) :-
    player(Team, Role, position(X1, Y1), stamina(S)), 
    S > 0, % Check stamina
    ball(position(X2, Y2)),                           
    
    XDiff is X2 - X1, 
    YDiff is Y2 - Y1, 
    sign(XDiff, DX), 
    sign(YDiff, DY), 
    
    % NewX is X1 + DX, 
    % NewY is Y1 + DY, 

    (   try_move(Team, Role, X1, Y1, DX, DY, NewX, NewY)
    ->  % เจอช่องที่เดินได้ (ไชน ไม่ตกขอบ) — เดินเลย
        NewS is S - 1,
        retract(player(Team, Role, position(X1, Y1), stamina(S))),
        assertz(player(Team, Role, position(NewX, NewY), stamina(NewS))),
        format('~w ~w moves to (~w, ~w) with stamina ~w~n', [Team, Role, NewX, NewY, NewS])
    ;   % หมดหนทางจริงๆ (โดนล้อมทุกด้าน หรือติดขอบแล้วเบี่ยงไม่ได้)
        format('~w ~w stays at (~w, ~w) — blocked or zone boundary~n', [Team, Role, X1, Y1])
    ).
   
% 2. Fallback rule if stamina is 0 (Player stays still)
move_towards_ball(Team, Role) :-
    player(Team, Role, _, stamina(0)),
    format('~w ~w is too tired to move!~n', [Team, Role]).
    

    
%-----------------------------------------KICK ZONE------------------------------------------------
%----- KICK FACT --------
% KICK POWER BY ROLE
kick_power(forward1, 6).
kick_power(forward2, 6).
kick_power(defender1, 4).
kick_power(defender2, 4).
kick_power(goalkeeper, 8).

% --- KICKING LOGIC ---

% Kick the ball towards the target goal
kick_ball(Team, Role) :-
    player(Team, Role, position(X1, Y1), stamina(S)),
    S > 0,
    ball(position(X2, Y2)),
    
    % Check if within 5 units
    abs(X1 - X2) =< 5, 
    abs(Y1 - Y2) =< 5,
    
    goal_area(Team, MinX, GoalMaxX, MinY, GoalMaxY), % เปลี่ยนชื่อตัวแปรกันชน
    
    GoalX is (MinX + GoalMaxX) // 2,  % center X of goal box
    GoalY is (MinY + GoalMaxY) // 2,  % center Y of goal box
    XDiff is GoalX - X2,
    YDiff is GoalY - Y2,
    sign(XDiff, DX),
    sign(YDiff, DY),

    kick_power(Role,Power),
    
    random_between(-1,1,RX),
    random_between(-1,1,RY),

    TempX is X2 + (DX * Power) + RX,
    TempY is Y2 + (DY * Power) + RY,

    field(size(FieldW, FieldH)),
    NewBallX is max(0,min(FieldW,TempX)),
    NewBallY is max(0,min(FieldH,TempY)),

    retract(ball(position(X2,Y2))),
    assertz(ball(position(NewBallX,NewBallY))),

    NewS is max(0, S - 2),
    retract(player(Team, Role, position(X1, Y1), stamina(S))),
    assertz(player(Team, Role, position(X1, Y1), stamina(NewS))),

    format('~w ~w kicks the ball to (~w, ~w)~n', [Team, Role, NewBallX, NewBallY]).

    

% --- GOALKEEPER LOGIC ---
% Goalkeeper catches the ball if close enough
catch_ball(Team, Role) :-
    player(Team, Role, position(X, Y), stamina(S)),
    Role = goalkeeper,
    ball(position(BX, BY)),

    % Check if within 2 units
    abs(X - BX) =< 2,
    abs(Y - BY) =< 2,

    % Catch and reset to center
    retract(ball(position(BX, BY))),
    assertz(ball(position(50, 35))),

    format('===================================================~n'),
    format('~w ~w catches the ball at (~w, ~w)!~n', [Team, Role, X, Y]),
    format('RESETTING FIELD FORMATIONS...~n'),
    format('===================================================~n'),
    
    % พาทุกคนกลับไปยืนตำแหน่งตามฟอร์เมชันเดิม และฟื้นฟู Stamina
    apply_formations,
    !.

% --- MAIN GAME LOOP ---

% Simulate one round of the game
% --- MAIN GAME LOOP ---

% Simulate one round of the game
simulate_round :-

    % 1. Check goal from previous kick_ball
    check_goal,

    % 2. Kicking attempts
    ( once((kick_ball(team1, forward1) ; kick_ball(team1, forward2) ; 
            kick_ball(team2, forward1) ; kick_ball(team2, forward2) ;
            kick_ball(team1, defender1) ; kick_ball(team1, defender2) ;
            kick_ball(team2, defender1) ; kick_ball(team2, defender2)
        ));   
    true),
    
    % 3. Movement
    
    move_towards_ball(team1, forward1),
    move_towards_ball(team1, forward2),
    move_towards_ball(team1, defender1),
    move_towards_ball(team1, defender2),
    goalkeeper_track_ball(team1),
    move_towards_ball(team2, forward1),
    move_towards_ball(team2, forward2),
    move_towards_ball(team2, defender1),
    move_towards_ball(team2, defender2),
    goalkeeper_track_ball(team2),
    
    % 4. Goalkeeper catches
    (catch_ball(team1, goalkeeper) ; true),
    (catch_ball(team2, goalkeeper) ; true),

    % 5. stamina recovery 
    recover_stamina(team1, goalkeeper),
    recover_stamina(team1, defender1),
    recover_stamina(team1, defender2),
    recover_stamina(team1, forward1),
    recover_stamina(team1, forward2),
    recover_stamina(team2, goalkeeper),
    recover_stamina(team2, defender1),
    recover_stamina(team2, defender2),
    recover_stamina(team2, forward1),
    recover_stamina(team2, forward2),
    
    check_substitutions,

    % 6. Report ball status
    ball(position(BX, BY)),
    format('Ball is now at (~w, ~w)~n', [BX, BY]).

    /*
    format('~n--- STAGE 1: GOAL CHECK ---~n'),
    % 1. Check goal from previous round
    check_goal,

    format('--- STAGE 2: KICKING ---~n'),
    % 2. Kicking attempts (ทุกคนมีสิทธิ์เตะถ้าบอลมาตกใกล้ตัว)
    (kick_ball(team1, forward1)  ; true),
    (kick_ball(team1, forward2)  ; true),
    (kick_ball(team1, defender1) ; true),
    (kick_ball(team1, defender2) ; true),
    (kick_ball(team1, goalkeeper); true),

    (kick_ball(team2, forward1)  ; true),
    (kick_ball(team2, forward2)  ; true),
    (kick_ball(team2, defender1) ; true),
    (kick_ball(team2, defender2) ; true),
    (kick_ball(team2, goalkeeper); true),
    
    format('--- STAGE 3: MOVEMENT ---~n'),
    % 3. Movement
    % Goalkeeper ขยับแค่แกน Y หน้าประตูตัวเอง
    goalkeeper_track_ball(team1),
    goalkeeper_track_ball(team2),
    
    % ตำแหน่งอื่นๆ วิ่งเข้าหาบอล
    move_towards_ball(team1, forward1),
    move_towards_ball(team1, forward2),
    move_towards_ball(team1, defender1),
    move_towards_ball(team1, defender2),
    
    move_towards_ball(team2, forward1),
    move_towards_ball(team2, forward2),
    move_towards_ball(team2, defender1),
    move_towards_ball(team2, defender2),
    
    format('--- STAGE 4: GOALKEEPER CATCH ---~n'),
    % 4. Goalkeeper catches (เช็คว่าบอลลอยมาเข้ามือไหม)
    (catch_ball(team1, goalkeeper) ; true),
    (catch_ball(team2, goalkeeper) ; true),

    format('--- STAGE 5: STAMINA & SUBS ---~n'),
    % 5. Stamina recovery (ฟื้นฟู Stamina สำหรับคนที่ไม่ได้ขยับตัว)
    recover_stamina(team1, goalkeeper),
    recover_stamina(team1, defender1),
    recover_stamina(team1, defender2),
    recover_stamina(team1, forward1),
    recover_stamina(team1, forward2),

    recover_stamina(team2, goalkeeper),
    recover_stamina(team2, defender1),
    recover_stamina(team2, defender2),
    recover_stamina(team2, forward1),
    recover_stamina(team2, forward2),
    
    % 6. Substitutions (เปลี่ยนตัวผู้เล่นที่ Stamina เป็น 0)
    check_substitutions,
    
    format('--- STAGE 6: REPORT ---~n'),
    % 7. Report ball status
    ball(position(BX, BY)),
    format('Ball is now at (~w, ~w)~n', [BX, BY]).
    */

% Base case to stop the simulation
run_simulation(0). 

% Recursive case to run N rounds
run_simulation(N) :- 
    N > 0,
    simulate_round,
    NextN is N - 1,
    run_simulation(NextN).

% ==========================================
% DYNAMIC FORMATION SYSTEM
% ==========================================

% สลับบทบาท Attack <-> Defend
swap_roles :-
    team_role(team1, Role1),
    team_role(team2, Role2),
    retractall(team_role(_, _)),
    assertz(team_role(team1, Role2)),
    assertz(team_role(team2, Role1)),
    apply_formations.

% โหลดแผนการยืนและ Zone ตาม Role ปัจจุบัน
%apply_formations :-
%    retractall(player(_, _, _, _)),
%    retractall(zone(_, _, _, _, _, _)),
%    team_role(team1, Role1), setup_team1(Role1),
%    team_role(team2, Role2), setup_team2(Role2).

apply_formations :-
    findall(stamina_data(Team, Role, S), player(Team, Role, _, stamina(S)), OldStamina),
    retractall(player(_, _, _, _)),
    retractall(zone(_, _, _, _, _, _)),

    team_role(team1, Role1), setup_team1(Role1),
    team_role(team2, Role2), setup_team2(Role2),

    restore_and_boost_stamina(OldStamina).

restore_and_boost_stamina([]).
restore_and_boost_stamina([stamina_data(Team, Role, OldS) | Rest]) :-
    NewS is min(100, OldS + 10), % บวก 10 แต่ไม่เกิน 100

    retract(player(Team, Role, Pos, _)), 
    assertz(player(Team, Role, Pos, stamina(NewS))),
    format('~w ~w recovers +10 stamina (Now: ~w) after goal!~n', [Team, Role, NewS]),
    restore_and_boost_stamina(Rest).

% ---------------------------------------------------
% TEAM 1 (เล่นฝั่งซ้ายเสมอ)
% ---------------------------------------------------
setup_team1(attack) :-
    assertz(player(team1, goalkeeper, position(2, 35), stamina(0))),
    assertz(player(team1, defender1, position(24, 35), stamina(0))),
    assertz(player(team1, defender2, position(38, 22), stamina(0))),
    assertz(player(team1, forward1, position(38, 47), stamina(0))),
    assertz(player(team1, forward2, position(50, 35), stamina(0))),

    assertz(zone(team1, goalkeeper, 0, 20, 0, 70)),
    assertz(zone(team1, defender1, 0, 70, 0, 70)),
    assertz(zone(team1, defender2, 0, 70, 0, 70)),
    assertz(zone(team1, forward1, 25, 100, 0, 70)),
    assertz(zone(team1, forward2, 25, 100, 0, 70)).

setup_team1(defend) :-
    assertz(player(team1, goalkeeper, position(2, 35), stamina(0))),
    assertz(player(team1, defender1, position(16, 47), stamina(0))),
    assertz(player(team1, defender2, position(16, 23), stamina(0))),
    assertz(player(team1, forward1, position(32, 47), stamina(0))),
    assertz(player(team1, forward2, position(32, 23), stamina(0))),
    assertz(zone(team1, goalkeeper, 0, 20, 0, 70)),
    assertz(zone(team1, defender1, 0, 50, 0, 70)),
    assertz(zone(team1, defender2, 0, 50, 0, 70)),
    assertz(zone(team1, forward1, 10, 60, 0, 70)),
    assertz(zone(team1, forward2, 10, 60, 0, 70)).

% ---------------------------------------------------
% TEAM 2 (เล่นฝั่งขวาเสมอ)
% ---------------------------------------------------
setup_team2(defend) :-
    assertz(player(team2, goalkeeper, position(98, 35), stamina(100))),
    assertz(player(team2, defender1, position(84, 47), stamina(100))),
    assertz(player(team2, defender2, position(84, 23), stamina(100))),
    assertz(player(team2, forward1, position(68, 47), stamina(100))),
    assertz(player(team2, forward2, position(68, 23), stamina(100))),
    assertz(zone(team2, goalkeeper, 80, 100, 0, 70)),
    assertz(zone(team2, defender1, 30, 100, 0, 70)),
    assertz(zone(team2, defender2, 30, 100, 0, 70)),
    assertz(zone(team2, forward1, 0, 75, 0, 70)),
    assertz(zone(team2, forward2, 0, 75, 0, 70)).

setup_team2(attack) :-
    assertz(player(team2, goalkeeper, position(98, 35), stamina(100))),
    assertz(player(team2, defender1, position(76, 35), stamina(100))),
    assertz(player(team2, defender2, position(62, 22), stamina(100))),
    assertz(player(team2, forward1, position(62, 47), stamina(100))),
    assertz(player(team2, forward2, position(50, 35), stamina(100))),
    assertz(zone(team2, goalkeeper, 80, 100, 0, 70)),
    assertz(zone(team2, defender1, 30, 100, 0, 70)),
    assertz(zone(team2, defender2, 30, 100, 0, 70)),
    assertz(zone(team2, forward1, 0, 75, 0, 70)),
    assertz(zone(team2, forward2, 0, 75, 0, 70)).
