% ==========================================
% ZONE 1: World Model & Knowledge Base
% Por&RR
% ==========================================

% ==========================================
% ZONE 2: Logic
% Nine&Prim&Proud
% ==========================================


% ==========================================
% ELEMENTARY ROBOCUP SIMULATION IN PROLOG
% Dynamic Formation + Role-Based Task System
% ==========================================


% ==========================================
% DYNAMIC DECLARATIONS
% ==========================================
:- dynamic ball/1.
:- dynamic player/4.
:- dynamic zone/6.
:- dynamic team_role/2.
:- dynamic goalkeeper_has_ball/1.
:- dynamic defender_has_ball/2.  % Track which defender is holding the ball
:- dynamic zone_center/4.


% ==========================================
% STATIC ENVIRONMENT
% ==========================================

field(size(100, 70)).
ball(position(50, 35)).

team_role(team1, attack).
team_role(team2, defend).

zone_center(team1, defender1, 25, 18).
zone_center(team1, defender2, 25, 52).
zone_center(team2, defender1, 75, 18).
zone_center(team2, defender2, 75, 52).

step_out_radius(8).

is_nearest_defender(Team, Role) :-
    player(Team, Role, position(DX, DY), _),
    ball(position(BX, BY)),
    distance(DX, DY, BX, BY, MyDist),
    \+ (
        player(Team, OtherRole, position(OX, OY), _),
        (OtherRole = defender1 ; OtherRole = defender2),
        OtherRole \= Role,
        distance(OX, OY, BX, BY, OtherDist),
        OtherDist < MyDist
    ).

% ==========================================
% INITIAL ZONES & POSITIONS
% ==========================================

zone(team1, goalkeeper,  0,  12, 25, 45).
zone(team1, defender1,   0,  50,  0, 38).
zone(team1, defender2,   0,  50, 32, 70).
zone(team1, forward1,   25, 100,  0, 38).
zone(team1, forward2,   25, 100, 32, 70).

zone(team2, goalkeeper, 88, 100, 25, 45).
zone(team2, defender1,  50, 100,  0, 38).
zone(team2, defender2,  50, 100, 32, 70).
zone(team2, forward1,    0,  75,  0, 38).
zone(team2, forward2,    0,  75, 32, 70).

within_zone(Team, Role, X, Y) :-
    zone(Team, Role, MinX, MaxX, MinY, MaxY),
    X >= MinX, X =< MaxX,
    Y >= MinY, Y =< MaxY.

is_resting(Team, Role) :-
    player(Team, Role, position(X, Y), _),
    ball(position(BX, BY)),
    abs(X - BX) > 20,
    abs(Y - BY) > 20.

ball_in_own_half(team1) :- ball(position(BX, _)), BX =< 50.
ball_in_own_half(team2) :- ball(position(BX, _)), BX >= 50.

player(team1, goalkeeper, position(2,  35), stamina(100)).
player(team1, defender1,  position(24, 18), stamina(100)).
player(team1, defender2,  position(24, 52), stamina(100)).
player(team1, forward1,   position(38, 22), stamina(100)).
player(team1, forward2,   position(43, 48), stamina(100)).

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

goal_area(team1, 98, 100, 30, 40).
goal_area(team2,  0,   2, 30, 40).

own_goal(team1,  0,   5, 30, 40).
own_goal(team2, 95, 100, 30, 40).

ball_in_goal(Team) :-
    ball(position(BX, BY)),
    goal_area(Team, MinX, MaxX, MinY, MaxY),
    BX >= MinX, BX =< MaxX,
    BY >= MinY, BY =< MaxY.

% ==========================================
% CORE LOGIC: GOALS, ROLES, STAMINA
% ==========================================

check_goal :-
    ball_in_goal(Team), !,
    format('===================================================~n'),
    format('~w SCORES! Swapping Formations...~n', [Team]),
    format('===================================================~n'),
    retract(ball(_)),
    assertz(ball(position(50, 35))),
    swap_roles.
check_goal.

swap_roles :-
    team_role(team1, Role1),
    team_role(team2, Role2),
    retractall(team_role(_, _)),
    assertz(team_role(team1, Role2)),
    assertz(team_role(team2, Role1)),
    apply_formations.

apply_formations :-
    findall(stamina_data(Team, Role, S),
            player(Team, Role, _, stamina(S)),
            OldStamina),
    retractall(player(_, _, _, _)),
    retractall(zone(_, _, _, _, _, _)),
    team_role(team1, Role1), setup_team(team1, Role1),
    team_role(team2, Role2), setup_team(team2, Role2),
    restore_stamina(OldStamina).

restore_stamina([]).
restore_stamina([stamina_data(Team, Role, OldS) | Rest]) :-
    NewS is min(100, OldS + 10),
    retract(player(Team, Role, Pos, _)),
    assertz(player(Team, Role, Pos, stamina(NewS))),
    format('  ~w ~w stamina restored: ~w -> ~w~n', [Team, Role, OldS, NewS]),
    restore_stamina(Rest).

setup_team(team1, attack) :-
    assertz(player(team1, goalkeeper, position(2,  35), stamina(100))),
    assertz(player(team1, defender1,  position(24, 18), stamina(100))),
    assertz(player(team1, defender2,  position(24, 52), stamina(100))),
    assertz(player(team1, forward1,   position(38, 22), stamina(100))),
    assertz(player(team1, forward2,   position(43, 48), stamina(100))),
    assertz(zone(team1, goalkeeper,  0,  12, 25, 45)),
    assertz(zone(team1, defender1,   0,  50,  0, 38)),
    assertz(zone(team1, defender2,   0,  50, 32, 70)),
    assertz(zone(team1, forward1,   25, 100,  0, 38)),
    assertz(zone(team1, forward2,   25, 100, 32, 70)),
    update_zone_centers(team1, attack).

setup_team(team1, defend) :-
    assertz(player(team1, goalkeeper, position(2,  35), stamina(100))),
    assertz(player(team1, defender1,  position(16, 18), stamina(100))),
    assertz(player(team1, defender2,  position(16, 52), stamina(100))),
    assertz(player(team1, forward1,   position(30, 22), stamina(100))),
    assertz(player(team1, forward2,   position(30, 48), stamina(100))),
    assertz(zone(team1, goalkeeper,  0,  12, 25, 45)),
    assertz(zone(team1, defender1,   0,  40,  0, 38)),
    assertz(zone(team1, defender2,   0,  40, 32, 70)),
    assertz(zone(team1, forward1,   10,  55,  0, 38)),
    assertz(zone(team1, forward2,   10,  55, 32, 70)),
    update_zone_centers(team1, defend).

setup_team(team2, defend) :-
    assertz(player(team2, goalkeeper, position(98, 35), stamina(100))),
    assertz(player(team2, defender1,  position(84, 18), stamina(100))),
    assertz(player(team2, defender2,  position(84, 52), stamina(100))),
    assertz(player(team2, forward1,   position(70, 22), stamina(100))),
    assertz(player(team2, forward2,   position(70, 48), stamina(100))),
    assertz(zone(team2, goalkeeper, 88, 100, 25, 45)),
    assertz(zone(team2, defender1,  60, 100,  0, 38)),
    assertz(zone(team2, defender2,  60, 100, 32, 70)),
    assertz(zone(team2, forward1,   45,  90,  0, 38)),
    assertz(zone(team2, forward2,   45,  90, 32, 70)),
    update_zone_centers(team2, defend).

setup_team(team2, attack) :-
    assertz(player(team2, goalkeeper, position(98, 35), stamina(100))),
    assertz(player(team2, defender1,  position(76, 18), stamina(100))),
    assertz(player(team2, defender2,  position(76, 52), stamina(100))),
    assertz(player(team2, forward1,   position(57, 22), stamina(100))),
    assertz(player(team2, forward2,   position(57, 48), stamina(100))),
    assertz(zone(team2, goalkeeper, 88, 100, 25, 45)),
    assertz(zone(team2, defender1,  50, 100,  0, 38)),
    assertz(zone(team2, defender2,  50, 100, 32, 70)),
    assertz(zone(team2, forward1,    0,  75,  0, 38)),
    assertz(zone(team2, forward2,    0,  75, 32, 70)),
    update_zone_centers(team2, attack).

update_zone_centers(Team, Type) :-
    retractall(zone_center(Team, _, _, _)),
    (Type = attack -> X1 = 25, X2 = 25 ; X1 = 16, X2 = 16),
    (Team = team2 -> TX1 is 100 - X1, TX2 is 100 - X2 ; TX1 = X1, TX2 = X2),
    assertz(zone_center(Team, defender1, TX1, 18)),
    assertz(zone_center(Team, defender2, TX2, 52)).

recovery_rate(goalkeeper, 10).
recovery_rate(defender1,   5).
recovery_rate(defender2,   5).
recovery_rate(forward1,    2).
recovery_rate(forward2,    2).

recover_stamina(Team, Role) :-
    is_resting(Team, Role),
    player(Team, Role, position(X, Y), stamina(S)),
    recovery_rate(Role, R),
    S < 100,
    NewS is min(100, S + R),
    retract(player(Team, Role, position(X, Y), stamina(S))),
    assertz(player(Team, Role, position(X, Y), stamina(NewS))),
    format('  ~w ~w rests — stamina ~w->~w~n', [Team, Role, S, NewS]).
recover_stamina(Team, Role) :-
    player(Team, Role, _, stamina(100)).
recover_stamina(Team, Role) :-
    \+ is_resting(Team, Role),
    player(Team, Role, _, stamina(_)).


% ==========================================
% UTILITY
% ==========================================

sign(X,  1) :- X > 0.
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
    ->  % เจอช่องที่เดินได้ (ไม่ชน ไม่ตกขอบ) — เดินเลย
        NewS is S - 1,
        retract(player(Team, Role, position(X1, Y1), stamina(S))),
        assertz(player(Team, Role, position(NewX, NewY), stamina(NewS))),
        format('~w ~w moves to (~w, ~w) with stamina ~w~n', [Team, Role, NewX, NewY, NewS])
    ;   % หมดหนทางจริงๆ (โดนล้อมทุกด้าน หรือติดขอบแล้วเบี่ยงไม่ได้)
        format('~w ~w stays at (~w, ~w) — blocked or zone boundary~n', [Team, Role, X1, Y1])
    ).

try_move(Team, Role, X1, Y1, S, TX, TY) :-
    within_zone(Team, Role, TX, TY),
    \+ occupied(TX, TY, Team, Role),
    NewS is S - 1,
    retract(player(Team, Role, position(X1, Y1), stamina(S))),
    assertz(player(Team, Role, position(TX, TY), stamina(NewS))),
    format('  ~w ~w (~w,~w)->>(~w,~w) stamina:~w~n',
           [Team, Role, X1, Y1, TX, TY, NewS]).

execute_move(Team, Role, CX, CY, S, TX, TY) :-
    XDiff is TX - CX, YDiff is TY - CY,
    sign(XDiff, DX), sign(YDiff, DY),
    StepX is CX + DX,  StepY is CY + DY,
    SideU is StepY + 1, SideD is StepY - 1,
    BackX is CX - DX,
    (   try_move(Team, Role, CX, CY, S, StepX, StepY)  % 1. straight
    ->  true
    ;   try_move(Team, Role, CX, CY, S, StepX, SideU)  % 2. sidestep up
    ->  true
    ;   try_move(Team, Role, CX, CY, S, StepX, SideD)  % 3. sidestep down
    ->  true
    ;   try_move(Team, Role, CX, CY, S, StepX, CY)     % 4. slide X
    ->  true
    ;   try_move(Team, Role, CX, CY, S, CX,     StepY)  % 5. slide Y
    ->  true
    ;   try_move(Team, Role, CX, CY, S, BackX, CY)     % 6. step backward
    ->  true
    ;   format('  ~w ~w stuck at (~w,~w)~n', [Team, Role, CX, CY])
    ).


% ==========================================
% GOALKEEPER TASKS
% ==========================================

goalkeeper_move(Team) :-
    player(Team, goalkeeper, position(GX, GY), stamina(S)),
    S > 0,
    ball(position(_, BY)),
    own_goal(Team, OGMinX, OGMaxX, _, _),
    GoalX is (OGMinX + OGMaxX) // 2,
    zone(Team, goalkeeper, _, _, ZMinY, ZMaxY),
    TargetY is max(ZMinY, min(ZMaxY, BY)),
    format('  ~w GK tracks ball Y=~w -> defending at (~w,~w)~n',
           [Team, BY, GoalX, TargetY]),
    execute_move(Team, goalkeeper, GX, GY, S, GoalX, TargetY).
goalkeeper_move(Team) :-
    player(Team, goalkeeper, _, stamina(0)),
    format('  ~w GK exhausted~n', [Team]).

catch_ball(Team) :-
    player(Team, goalkeeper, position(GX, GY), stamina(_)),
    ball(position(BX, BY)),
    distance(GX, GY, BX, BY, D), D =< 3,
    retract(ball(position(BX, BY))),
    assertz(ball(position(50, 35))),


% ==========================================
% FIXED DEFENDER LOGIC (Combined Tasks)
% ==========================================

defender_logic(Team, Role) :-
    player(Team, Role, position(DX, DY), stamina(S)),
    S > 0,
    ball(position(BX, BY)),
    (   % PRIORITY 1: Distribute ball if already holding it
        defender_has_ball(Team, Role)
    ->  defender_send_ball(Team, Role)

    % PRIORITY 2: Intercept ball if very close
    ;   distance(DX, DY, BX, BY, Dist), Dist =< 5,
        is_nearest_defender(Team, Role)
    ->  defender_intercept(Team, Role)

    % PRIORITY 3: Block threatening opponent
    ;   defender_should_block(Team, Role, BlockX, BlockY)
    ->  format('  ~w ~w BLOCKS toward (~w,~w)~n', [Team, Role, BlockX, BlockY]),
        execute_move(Team, Role, DX, DY, S, BlockX, BlockY)

    % PRIORITY 4: Standard movement (Step out or Hold zone)
    ;   defender_move_standard(Team, Role, DX, DY, S)
    ), !.

defender_logic(Team, Role) :-
    player(Team, Role, _, stamina(0)),
    format('  ~w ~w exhausted!~n', [Team, Role]).

% Sub-task: Intercept logic
defender_intercept(Team, Role) :-
    player(Team, Role, position(DX, DY), _),
    retract(ball(position(_, _))),
    assertz(ball(position(DX, DY))),
    assertz(defender_has_ball(Team, Role)),
    format('  ~w ~w INTERCEPTS ball at (~w,~w)!~n', [Team, Role, DX, DY]).

% Sub-task: Send ball logic
defender_send_ball(Team, Role) :-
    player(Team, Role, position(DX, DY), _),
    nearest_teammate(Team, Role, DX, DY, TargetRole),
    player(Team, TargetRole, position(TX, TY), _),
    retract(ball(position(DX, DY))),
    assertz(ball(position(TX, TY))),
    retract(defender_has_ball(Team, Role)),
    format('  ~w ~w SENDS ball to ~w at (~w,~w)~n', [Team, Role, TargetRole, TX, TY]).

% Sub-task: Block check logic
defender_should_block(Team, Role, BlockX, BlockY) :-
    player(Team, Role, position(DX, DY), _),
    (Team = team1 -> Opp = team2, GoalX = 2 ; Opp = team1, GoalX = 97),
    player(Opp, _, position(OX, OY), _),
    ball_in_own_half(Team),
    distance(DX, DY, OX, OY, DistToFwd),
    DistToFwd =< 25,
    BlockX is (OX + GoalX) // 2,
    BlockY is OY.

% Sub-task: Default movement logic
defender_move_standard(Team, Role, DX, DY, S) :-
    ball(position(BX, BY)),
    step_out_radius(R),
    distance(DX, DY, BX, BY, Dist),
    (   Dist =< R, is_nearest_defender(Team, Role), ball_in_own_half(Team)
    ->  format('  ~w ~w STEPS OUT to ball (~w,~w)~n', [Team, Role, BX, BY]),
        execute_move(Team, Role, DX, DY, S, BX, BY)
    ;   zone_center(Team, Role, CX, CY),
        distance(DX, DY, CX, CY, HomeDist),
        (   HomeDist > 2
        ->  format('  ~w ~w HOLDS — drifting to (~w,~w)~n', [Team, Role, CX, CY]),
            execute_move(Team, Role, DX, DY, S, CX, CY)
        ;   format('  ~w ~w HOLDS at zone center (~w,~w)~n', [Team, Role, DX, DY])
        )
    ).


% ==========================================
% FORWARD TASKS
% ==========================================

kick_power(forward1, 6).
kick_power(forward2, 6).

forward_kick(Team, Role) :-
    player(Team, Role, position(FX, FY), stamina(_)),
    ball(position(BX, BY)),
    abs(FX - BX) =< 10, abs(FY - BY) =< 10,
    goal_area(Team, GMinX, GMaxX, GMinY, GMaxY),
    GoalX is (GMinX + GMaxX) // 2,
    GoalY is (GMinY + GMaxY) // 2,
    XDiff is GoalX - BX, YDiff is GoalY - BY,
    sign(XDiff, DX), sign(YDiff, DY),
    kick_power(Role, Power),
    random_between(-1, 1, RX), random_between(-1, 1, RY),
    TempX is BX + (DX * Power) + RX,
    TempY is BY + (DY * Power) + RY,
    field(size(FW, FH)),
    NewBX is max(0, min(FW, TempX)),
    NewBY is max(0, min(FH, TempY)),
    retract(ball(position(BX, BY))),
    assertz(ball(position(NewBX, NewBY))),
    format('  ~w ~w KICKS (~w,~w)->>(~w,~w)~n',
           [Team, Role, BX, BY, NewBX, NewBY]).

forward_press(Team, Role) :-
    player(Team, Role, position(FX, FY), stamina(S)),
    S > 0,
    (Team = team1 -> Opp = team2 ; Opp = team1),
    ball(position(BX, BY)),
    player(Opp, OppRole, position(OX, OY), _),
    (OppRole = defender1 ; OppRole = defender2),
    abs(OX - BX) =< 10, abs(OY - BY) =< 10,
    abs(FX - OX) =< 25, !,
    format('  ~w ~w PRESSES ~w ~w at (~w,~w)~n', [Team, Role, Opp, OppRole, OX, OY]),
    execute_move(Team, Role, FX, FY, S, OX, OY).
forward_press(_, _).

forward_attacking_run(Team, Role) :-
    player(Team, Role, position(FX, FY), stamina(S)),
    S > 0,
    ball(position(BX, BY)),
    distance(FX, FY, BX, BY, D), D > 15,
    goal_area(Team, GMinX, GMaxX, GMinY, GMaxY),
    RunX is (GMinX + GMaxX) // 2 - 10,
    RunY is (GMinY + GMaxY) // 2,
    format('  ~w ~w ATTACKING RUN to (~w,~w)~n', [Team, Role, RunX, RunY]),
    execute_move(Team, Role, FX, FY, S, RunX, RunY).
forward_attacking_run(_, _).

forward_move(Team, Role) :-
    player(Team, Role, position(FX, FY), stamina(S)),
    S > 0,
    ball(position(BX, BY)),
    format('  ~w ~w CHASES ball at (~w,~w)~n', [Team, Role, BX, BY]),
    execute_move(Team, Role, FX, FY, S, BX, BY).


% ==========================================
% MAIN GAME LOOP
% ==========================================

simulate_round :-
    write('[Phase 1] Goal check'), nl, check_goal,

    write('[Phase 2] Forward kicks'), nl,
    (forward_kick(team1, forward1) ; true),
    (forward_kick(team1, forward2) ; true),
    (forward_kick(team2, forward1) ; true),
    (forward_kick(team2, forward2) ; true),

    write('[Phase 3] GK distribution'), nl,
    goalkeeper_distribute(team1), goalkeeper_distribute(team2),

    write('[Phase 4] Player movement'), nl,
    goalkeeper_move(team1), goalkeeper_move(team2),

    % Defenders using the fixed logic (No double movement)
    defender_logic(team1, defender1), defender_logic(team1, defender2),
    defender_logic(team2, defender1), defender_logic(team2, defender2),

    % Forwards using separate tasks
    (forward_press(team1, forward1) ; forward_attacking_run(team1, forward1) ; forward_move(team1, forward1)),
    (forward_press(team1, forward2) ; forward_attacking_run(team1, forward2) ; forward_move(team1, forward2)),
    (forward_press(team2, forward1) ; forward_attacking_run(team2, forward1) ; forward_move(team2, forward1)),
    (forward_press(team2, forward2) ; forward_attacking_run(team2, forward2) ; forward_move(team2, forward2)),

    write('[Phase 5] GK catches'), nl,
    (catch_ball(team1) ; true), (catch_ball(team2) ; true),

    write('[Phase 6] Stamina recovery'), nl,
    recover_stamina(team1, goalkeeper), recover_stamina(team1, defender1),
    recover_stamina(team1, defender2), recover_stamina(team1, forward1),
    recover_stamina(team1, forward2), recover_stamina(team2, goalkeeper),
    recover_stamina(team2, defender1), recover_stamina(team2, defender2),
    recover_stamina(team2, forward1), recover_stamina(team2, forward2),

    write('[Phase 7] End of round'), nl,
    ball(position(BX, BY)), format('  Ball at (~w,~w)~n', [BX, BY]),
    forall(player(T, R, position(PX, PY), stamina(PS)),
           format('  ~w ~w at (~w,~w) stamina:~w~n', [T, R, PX, PY, PS])).


% ==========================================
% SIMULATION RUNNER
% ==========================================
run_simulation(0) :-
    write('=== Simulation complete ==='), nl.
run_simulation(N) :-
    N > 0,
    format('~n=== ROUND ~w ===~n', [N]),
    simulate_round,
    NextN is N - 1,
    run_simulation(NextN).