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
%
%   GOALKEEPER — track ball Y, catch, distribute to nearest defender
%   DEFENDER   — stay own half, clear danger, block opponent forwards,
%                chase when ball in own half, hold when ball away
%   FORWARD    — press opponent defenders, make attacking runs,
%                kick toward goal when near ball, chase ball
% ==========================================


% ==========================================
% DYNAMIC DECLARATIONS
% zone and player are dynamic so formation swaps can retract/reassert them
% ==========================================
:- dynamic ball/1.
:- dynamic player/4.
:- dynamic zone/6.
:- dynamic team_role/2.
:- dynamic goalkeeper_has_ball/1.  % set on catch, cleared after distribute


% ==========================================
% STATIC ENVIRONMENT
% ==========================================

field(size(100, 70)).
ball(position(50, 35)).

% Starting formations: team1 attacks, team2 defends
team_role(team1, attack).
team_role(team2, defend).


% ==========================================
% INITIAL ZONES
% Loaded at startup — retracted and replaced on each formation swap
%
% FIX 1: Added goalkeeper zones (were completely missing)
% FIX 7: team1 defenders MaxX=50 — own half only
% FIX 8: team2 defenders MinX=50 — own half only
% FIX 9: GK zone Y tracks goal width (25-45) not full field
% ==========================================

% --- TEAM 1 initial zones (attack formation) ---
zone(team1, goalkeeper,  0,  12, 25, 45).  % FIX 1: was missing entirely
zone(team1, defender1,   0,  50,  0, 38).  % FIX 7: MaxX=50 own half only
zone(team1, defender2,   0,  50, 32, 70).  % FIX 7: MaxX=50 own half only
zone(team1, forward1,   25, 100,  0, 38).
zone(team1, forward2,   25, 100, 32, 70).

% --- TEAM 2 initial zones (defend formation) ---
zone(team2, goalkeeper, 88, 100, 25, 45).  % FIX 1: was missing entirely
zone(team2, defender1,  50, 100,  0, 38).  % FIX 8: MinX=50 own half only
zone(team2, defender2,  50, 100, 32, 70).  % FIX 8: MinX=50 own half only
zone(team2, forward1,    0,  75,  0, 38).
zone(team2, forward2,    0,  75, 32, 70).

% Succeeds if (X,Y) is within this team+role's allowed zone
within_zone(Team, Role, X, Y) :-
    zone(Team, Role, MinX, MaxX, MinY, MaxY),
    X >= MinX, X =< MaxX,
    Y >= MinY, Y =< MaxY.

% Player is resting if more than 20 units from ball on both axes
is_resting(Team, Role) :-
    player(Team, Role, position(X, Y), _),
    ball(position(BX, BY)),
    abs(X - BX) > 20,
    abs(Y - BY) > 20.

% Ball is in this team's own half
ball_in_own_half(team1) :- ball(position(BX, _)), BX =< 50.
ball_in_own_half(team2) :- ball(position(BX, _)), BX >= 50.


% ==========================================
% INITIAL PLAYER POSITIONS
%
% FIX 4: team1 forward2 was at (50,35) — same as ball — moved to (43,48)
% Players spread across Y corridors to prevent overlap
% ==========================================

% --- TEAM 1 (attacks RIGHT, defends LEFT) ---
player(team1, goalkeeper, position(2,  35), stamina(100)).
player(team1, defender1,  position(24, 18), stamina(100)).
player(team1, defender2,  position(24, 52), stamina(100)).
player(team1, forward1,   position(38, 22), stamina(100)).
player(team1, forward2,   position(43, 48), stamina(100)).  % FIX 4

% --- TEAM 2 (attacks LEFT, defends RIGHT) ---
player(team2, goalkeeper, position(98, 35), stamina(100)).
player(team2, defender1,  position(76, 18), stamina(100)).
player(team2, defender2,  position(76, 52), stamina(100)).
player(team2, forward1,   position(62, 22), stamina(100)).
player(team2, forward2,   position(62, 48), stamina(100)).


% ==========================================
% GOAL AREAS
% team1 attacks RIGHT goal (X=98-100), team2 attacks LEFT goal (X=0-2)
% Both centered at Y=35, width=10 (Y:30-40)
% ==========================================
goal_area(team1, 98, 100, 30, 40).
goal_area(team2,  0,   2, 30, 40).

ball_in_goal(Team) :-
    ball(position(BX, BY)),
    goal_area(Team, MinX, MaxX, MinY, MaxY),
    BX >= MinX, BX =< MaxX,
    BY >= MinY, BY =< MaxY.


% ==========================================
% CHECK GOAL + SWAP FORMATIONS
% On goal: reset ball, swap team roles, apply new formations
% ==========================================
check_goal :-
    ball_in_goal(Team), !,
    format('===================================================~n'),
    format('~w SCORES! Swapping Formations...~n', [Team]),
    format('===================================================~n'),
    retract(ball(_)),
    assertz(ball(position(50, 35))),
    swap_roles.
check_goal.  % no goal — continue silently

% Swap attack/defend roles between teams, then reload formations
swap_roles :-
    team_role(team1, Role1),
    team_role(team2, Role2),
    retractall(team_role(_, _)),
    assertz(team_role(team1, Role2)),
    assertz(team_role(team2, Role1)),
    apply_formations.

% Reload all player positions and zones for new roles
% Preserve and boost stamina by +10 for all players (post-goal recovery)
apply_formations :-
    findall(stamina_data(Team, Role, S),
            player(Team, Role, _, stamina(S)),
            OldStamina),
    retractall(player(_, _, _, _)),
    retractall(zone(_, _, _, _, _, _)),
    team_role(team1, Role1), setup_team(team1, Role1),
    team_role(team2, Role2), setup_team(team2, Role2),
    restore_stamina(OldStamina).

% Restore each player's stamina + bonus 10 (post-goal boost, capped at 100)
restore_stamina([]).
restore_stamina([stamina_data(Team, Role, OldS) | Rest]) :-
    NewS is min(100, OldS + 10),
    retract(player(Team, Role, Pos, _)),
    assertz(player(Team, Role, Pos, stamina(NewS))),
    format('  ~w ~w stamina restored: ~w -> ~w~n', [Team, Role, OldS, NewS]),
    restore_stamina(Rest).


% ==========================================
% FORMATION SETUPS
% setup_team(Team, Formation)
%
% FIX 5: Players start with stamina(100) not stamina(0)
%         (restore_stamina replaces this with actual restored value)
% FIX 6: No player spawns at (50,35) — ball center
% FIX 9: GK zones have narrow Y (25-45) not full height
% FIX 7/8: Defender zones respect midline strictly
% ==========================================

% --- TEAM 1 ATTACK (pushes right, strong presence near opponent goal) ---
setup_team(team1, attack) :-
    assertz(player(team1, goalkeeper, position(2,  35), stamina(100))),
    assertz(player(team1, defender1,  position(24, 18), stamina(100))),
    assertz(player(team1, defender2,  position(24, 52), stamina(100))),
    assertz(player(team1, forward1,   position(38, 22), stamina(100))),
    assertz(player(team1, forward2,   position(43, 48), stamina(100))),  % FIX 6
    assertz(zone(team1, goalkeeper,  0,  12, 25, 45)),  % FIX 9: tight Y
    assertz(zone(team1, defender1,   0,  50,  0, 38)),  % FIX 7: own half
    assertz(zone(team1, defender2,   0,  50, 32, 70)),  % FIX 7: own half
    assertz(zone(team1, forward1,   25, 100,  0, 38)),
    assertz(zone(team1, forward2,   25, 100, 32, 70)).

% --- TEAM 1 DEFEND (drops back, compact shape) ---
setup_team(team1, defend) :-
    assertz(player(team1, goalkeeper, position(2,  35), stamina(100))),
    assertz(player(team1, defender1,  position(16, 18), stamina(100))),
    assertz(player(team1, defender2,  position(16, 52), stamina(100))),
    assertz(player(team1, forward1,   position(30, 22), stamina(100))),
    assertz(player(team1, forward2,   position(30, 48), stamina(100))),
    assertz(zone(team1, goalkeeper,  0,  12, 25, 45)),  % FIX 9: tight Y
    assertz(zone(team1, defender1,   0,  40,  0, 38)),  % deeper own half
    assertz(zone(team1, defender2,   0,  40, 32, 70)),
    assertz(zone(team1, forward1,   10,  55,  0, 38)),  % limited forward range
    assertz(zone(team1, forward2,   10,  55, 32, 70)).

% --- TEAM 2 DEFEND (drops back, compact shape) ---
setup_team(team2, defend) :-
    assertz(player(team2, goalkeeper, position(98, 35), stamina(100))),
    assertz(player(team2, defender1,  position(84, 18), stamina(100))),
    assertz(player(team2, defender2,  position(84, 52), stamina(100))),
    assertz(player(team2, forward1,   position(70, 22), stamina(100))),
    assertz(player(team2, forward2,   position(70, 48), stamina(100))),
    assertz(zone(team2, goalkeeper, 88, 100, 25, 45)),  % FIX 9: tight Y
    assertz(zone(team2, defender1,  60, 100,  0, 38)),  % deeper own half
    assertz(zone(team2, defender2,  60, 100, 32, 70)),
    assertz(zone(team2, forward1,   45,  90,  0, 38)),  % limited forward range
    assertz(zone(team2, forward2,   45,  90, 32, 70)).

% --- TEAM 2 ATTACK (pushes left, strong presence near opponent goal) ---
setup_team(team2, attack) :-
    assertz(player(team2, goalkeeper, position(98, 35), stamina(100))),
    assertz(player(team2, defender1,  position(76, 18), stamina(100))),
    assertz(player(team2, defender2,  position(76, 52), stamina(100))),
    assertz(player(team2, forward1,   position(57, 22), stamina(100))),
    assertz(player(team2, forward2,   position(57, 48), stamina(100))),  % FIX 6
    assertz(zone(team2, goalkeeper, 88, 100, 25, 45)),  % FIX 9: tight Y
    assertz(zone(team2, defender1,  50, 100,  0, 38)),  % FIX 8: own half
    assertz(zone(team2, defender2,  50, 100, 32, 70)),  % FIX 8: own half
    assertz(zone(team2, forward1,    0,  75,  0, 38)),
    assertz(zone(team2, forward2,    0,  75, 32, 70)).


% ==========================================
% STAMINA RECOVERY
% ==========================================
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
sign(X,  0) :- X =:= 0.

% FIX 2: occupied/4 correctly excludes self using \+ AND
% Original used (A \= B ; C \= D) which is OR — matches self whenever one arg differs
occupied(X, Y, Team, Role) :-
    player(OtherTeam, OtherRole, position(X, Y), _),
    \+ (OtherTeam = Team, OtherRole = Role).  % FIX: must differ on BOTH axes

% Chebyshev distance
distance(X1, Y1, X2, Y2, D) :-
    DX is abs(X1 - X2),
    DY is abs(Y1 - Y2),
    D is max(DX, DY).

% Find nearest teammate (excludes self and goalkeeper)
nearest_teammate(Team, Role, TX, TY, NearRole) :-
    player(Team, NearRole, position(NX, NY), _),
    NearRole \= Role,
    NearRole \= goalkeeper,
    distance(TX, TY, NX, NY, D),
    \+ (
        player(Team, Other, position(OX, OY), _),
        Other \= Role, Other \= goalkeeper, Other \= NearRole,
        distance(TX, TY, OX, OY, D2), D2 < D
    ).

% try_move: one movement attempt — succeeds if within zone and unoccupied
try_move(Team, Role, X1, Y1, S, TX, TY) :-
    within_zone(Team, Role, TX, TY),
    \+ occupied(TX, TY, Team, Role),
    NewS is S - 1,
    retract(player(Team, Role, position(X1, Y1), stamina(S))),
    assertz(player(Team, Role, position(TX, TY), stamina(NewS))),
    format('  ~w ~w (~w,~w)->>(~w,~w) stamina:~w~n',
           [Team, Role, X1, Y1, TX, TY, NewS]).

% execute_move: 7-priority movement toward target (TX,TY)
% 1=straight 2=sidestep+ 3=sidestep- 4=slideX 5=slideY 6=backward 7=stuck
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
    ;   try_move(Team, Role, CX, CY, S, CX,    StepY)  % 5. slide Y
    ->  true
    ;   try_move(Team, Role, CX, CY, S, BackX, CY)     % 6. step backward
    ->  true
    ;   format('  ~w ~w stuck at (~w,~w)~n', [Team, Role, CX, CY])
    ).


% ==========================================
% ==========================================
%   GOALKEEPER TASKS
%
%   Task 1: Stay inside goal zone       [enforced by within_zone]
%   Task 2: Track ball Y — slide to match ball height
%   Task 3: Catch ball if within 3 units
%   Task 4: Distribute to nearest defender after catch
% ==========================================
% ==========================================

% TASK 2: Track ball Y — stay at goal X, mirror ball's Y position
goalkeeper_move(Team) :-
    player(Team, goalkeeper, position(GX, GY), stamina(S)),
    S > 0,
    ball(position(_, BY)),
    goal_area(Team, GAMinX, GAMaxX, _, _),
    GoalX is (GAMinX + GAMaxX) // 2,          % stay near goal center X
    zone(Team, goalkeeper, _, _, ZMinY, ZMaxY),
    TargetY is max(ZMinY, min(ZMaxY, BY)),    % clamp Y to zone
    format('  ~w GK tracks ball Y=~w -> (~w,~w)~n', [Team, BY, GoalX, TargetY]),
    execute_move(Team, goalkeeper, GX, GY, S, GoalX, TargetY).
goalkeeper_move(Team) :-
    player(Team, goalkeeper, _, stamina(0)),
    format('  ~w GK exhausted~n', [Team]).

% TASK 3: Catch ball if within 3 units
catch_ball(Team) :-
    player(Team, goalkeeper, position(GX, GY), stamina(_)),
    ball(position(BX, BY)),
    abs(GX - BX) =< 3,
    abs(GY - BY) =< 3,
    retract(ball(position(BX, BY))),
    assertz(ball(position(GX, GY))),
    assertz(goalkeeper_has_ball(Team)),
    format('  ~w GK CATCHES at (~w,~w)!~n', [Team, GX, GY]).

% TASK 4: Distribute (pass) to nearest defender after catching
goalkeeper_distribute(Team) :-
    goalkeeper_has_ball(Team), !,
    player(Team, goalkeeper, position(GX, GY), _),
    nearest_teammate(Team, goalkeeper, GX, GY, TargetRole),
    player(Team, TargetRole, position(TX, TY), _),
    ball(position(BX, BY)),
    retract(ball(position(BX, BY))),
    assertz(ball(position(TX, TY))),
    retract(goalkeeper_has_ball(Team)),
    format('  ~w GK DISTRIBUTES to ~w at (~w,~w)~n', [Team, TargetRole, TX, TY]).
goalkeeper_distribute(_).


% ==========================================
% ==========================================
%   DEFENDER TASKS
%
%   Task 1: Stay in own half            [enforced by zone]
%   Task 2: Ball in own half  → chase ball aggressively
%   Task 3: Ball in opp half  → hold current position
%   Task 4: Near ball in own half → clear ball past midline
%   Task 5: Opponent forward nearby + ball in own half → block them
% ==========================================
% ==========================================

% TASK 4: Clear ball — kick it past midline to safety
clear_ball(team1, Role) :-
    player(team1, Role, position(DX, DY), stamina(_)),
    ball(position(BX, BY)),
    abs(DX - BX) =< 8, abs(DY - BY) =< 8,
    BX < 50, !,                              % ball in own half
    retract(ball(position(BX, BY))),
    assertz(ball(position(55, 35))),          % clear past midline
    format('  team1 ~w CLEARS (~w,~w)->>(55,35)~n', [Role, BX, BY]).
clear_ball(team2, Role) :-
    player(team2, Role, position(DX, DY), stamina(_)),
    ball(position(BX, BY)),
    abs(DX - BX) =< 8, abs(DY - BY) =< 8,
    BX > 50, !,                              % ball in own half
    retract(ball(position(BX, BY))),
    assertz(ball(position(45, 35))),          % clear past midline
    format('  team2 ~w CLEARS (~w,~w)->>(45,35)~n', [Role, BX, BY]).
clear_ball(_, _).

% TASK 5: Block — move to intercept nearby threatening opponent forward
defender_block(Team, Role) :-
    player(Team, Role, position(DX, DY), stamina(S)),
    S > 0,
    (Team = team1 -> Opp = team2 ; Opp = team1),
    player(Opp, OppRole, position(OX, OY), _),
    (OppRole = forward1 ; OppRole = forward2),
    ball_in_own_half(Team),
    abs(DX - OX) =< 20, abs(DY - OY) =< 20,
    !,
    format('  ~w ~w BLOCKS ~w ~w at (~w,~w)~n',
           [Team, Role, Opp, OppRole, OX, OY]),
    execute_move(Team, Role, DX, DY, S, OX, OY).
defender_block(_, _).

% TASK 2+3: Chase when ball in own half; hold when ball is away
defender_move(Team, Role) :-
    player(Team, Role, position(DX, DY), stamina(S)),
    S > 0,
    ball(position(BX, BY)),
    ball_in_own_half(Team), !,
    format('  ~w ~w CHASES ball~n', [Team, Role]),
    execute_move(Team, Role, DX, DY, S, BX, BY).
defender_move(Team, Role) :-
    player(Team, Role, position(DX, DY), stamina(_)),
    format('  ~w ~w HOLDS at (~w,~w)~n', [Team, Role, DX, DY]).


% ==========================================
% ==========================================
%   FORWARD TASKS
%
%   Task 1: Chase ball anywhere in allowed zone
%   Task 2: Near ball → kick toward opponent goal
%   Task 3: Opponent defender near ball → press them
%   Task 4: Far from ball (>15) → make attacking run toward goal
% ==========================================
% ==========================================

kick_power(forward1, 6).
kick_power(forward2, 6).

% TASK 2: Kick toward opponent goal if within 10 units of ball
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

% TASK 3: Press — move toward opponent defender who has the ball nearby
forward_press(Team, Role) :-
    player(Team, Role, position(FX, FY), stamina(S)),
    S > 0,
    (Team = team1 -> Opp = team2 ; Opp = team1),
    ball(position(BX, BY)),
    player(Opp, OppRole, position(OX, OY), _),
    (OppRole = defender1 ; OppRole = defender2),
    abs(OX - BX) =< 10, abs(OY - BY) =< 10,
    abs(FX - OX) =< 25,
    !,
    format('  ~w ~w PRESSES ~w ~w at (~w,~w)~n',
           [Team, Role, Opp, OppRole, OX, OY]),
    execute_move(Team, Role, FX, FY, S, OX, OY).
forward_press(_, _).

% TASK 4: Attacking run — position near opponent goal when far from ball
forward_attacking_run(Team, Role) :-
    player(Team, Role, position(FX, FY), stamina(S)),
    S > 0,
    ball(position(BX, BY)),
    distance(FX, FY, BX, BY, D),
    D > 15,
    goal_area(Team, GMinX, GMaxX, GMinY, GMaxY),
    RunX is (GMinX + GMaxX) // 2 - 10,
    RunY is (GMinY + GMaxY) // 2,
    format('  ~w ~w ATTACKING RUN to (~w,~w)~n', [Team, Role, RunX, RunY]),
    execute_move(Team, Role, FX, FY, S, RunX, RunY).
forward_attacking_run(_, _).

% TASK 1: Chase ball (primary fallback movement)
forward_move(Team, Role) :-
    player(Team, Role, position(FX, FY), stamina(S)),
    S > 0,
    ball(position(BX, BY)),
    format('  ~w ~w CHASES ball at (~w,~w)~n', [Team, Role, BX, BY]),
    execute_move(Team, Role, FX, FY, S, BX, BY).
forward_move(Team, Role) :-
    player(Team, Role, _, stamina(0)),
    format('  ~w ~w exhausted!~n', [Team, Role]).


% ==========================================
% ==========================================
%   MAIN GAME LOOP
%
%   Phase 1: Check goal + swap formation if scored
%   Phase 2: Forwards kick
%   Phase 3: Defenders clear danger
%   Phase 4: GK distributes if holding ball
%   Phase 5: All players move per role
%   Phase 6: GK catches
%   Phase 7: Stamina recovery
%   Phase 8: Report state
% ==========================================
% ==========================================

simulate_round :-

    % PHASE 1: Check goal — triggers formation swap if scored
    write('[Phase 1] Goal check'), nl,
    check_goal,

    % PHASE 2: Forwards kick toward goal if within range
    write('[Phase 2] Forward kicks'), nl,
    (forward_kick(team1, forward1) ; true),
    (forward_kick(team1, forward2) ; true),
    (forward_kick(team2, forward1) ; true),
    (forward_kick(team2, forward2) ; true),

    % PHASE 3: Defenders clear ball if in own half and nearby
    write('[Phase 3] Defender clears'), nl,
    (clear_ball(team1, defender1) ; true),
    (clear_ball(team1, defender2) ; true),
    (clear_ball(team2, defender1) ; true),
    (clear_ball(team2, defender2) ; true),

    % PHASE 4: GK distributes if holding ball from previous catch
    write('[Phase 4] GK distribution'), nl,
    goalkeeper_distribute(team1),
    goalkeeper_distribute(team2),

    % PHASE 5: Role-based movement
    write('[Phase 5] Player movement'), nl,

    % Goalkeepers: slide to match ball Y, stay near goal
    goalkeeper_move(team1),
    goalkeeper_move(team2),

    % Defenders: block first, then chase/hold based on ball location
    defender_block(team1, defender1),
    defender_block(team1, defender2),
    defender_block(team2, defender1),
    defender_block(team2, defender2),
    defender_move(team1, defender1),
    defender_move(team1, defender2),
    defender_move(team2, defender1),
    defender_move(team2, defender2),

    % Forwards: press -> attacking run -> chase
    forward_press(team1, forward1),
    forward_press(team1, forward2),
    forward_press(team2, forward1),
    forward_press(team2, forward2),
    forward_attacking_run(team1, forward1),
    forward_attacking_run(team1, forward2),
    forward_attacking_run(team2, forward1),
    forward_attacking_run(team2, forward2),
    forward_move(team1, forward1),
    forward_move(team1, forward2),
    forward_move(team2, forward1),
    forward_move(team2, forward2),

    % PHASE 6: GK catch attempts
    write('[Phase 6] GK catches'), nl,
    (catch_ball(team1) ; true),
    (catch_ball(team2) ; true),

    % PHASE 7: Stamina recovery for resting players
    write('[Phase 7] Stamina recovery'), nl,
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

    % PHASE 8: Report all positions and ball location
    write('[Phase 8] End of round'), nl,
    ball(position(BX, BY)),
    format('  Ball at (~w,~w)~n', [BX, BY]),
    forall(
        player(T, R, position(PX, PY), stamina(PS)),
        format('  ~w ~w at (~w,~w) stamina:~w~n', [T, R, PX, PY, PS])
    ).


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