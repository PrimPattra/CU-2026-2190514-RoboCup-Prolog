% ---------- 1. Game Setup & Initial Facts ----------
:- use_module(library(random)). % import random number functions
:- set_random(seed(random)).

% Dynamic Facts:
:- dynamic ball/1.
:- dynamic player/4.
:- dynamic zone/6.
:- dynamic team_role/2.
:- dynamic substitutions/2.
:- dynamic score/2.
:- dynamic game_over/0.
:- dynamic last_ball/1.
:- dynamic stuck_counter/1.
:- dynamic bench_player/3.


% Initial scores for both teams
score(team1, 0).
score(team2, 0).

% Bench (substitute) players — each team has 2 subs on the bench
bench_player(team1, sub1, 100).
bench_player(team1, sub2, 100).
bench_player(team2, sub1, 100).
bench_player(team2, sub2, 100).

% Initial stuck counter
stuck_counter(0).

field(size(100, 70)). % Field dimension --> Width:100 Height: 70
ball(position(50, 35)). % Ball is initially in the center of the field

% ---------- 2. Field Zone ----------
% True if position is within the allowed zone
within_zone(Team, Role, X, Y) :-
    zone(Team, Role, MinX, MaxX, MinY, MaxY),
    X >= MinX, X =< MaxX,
    Y >= MinY, Y =< MaxY.

% ---------- 3. Movement System ----------
min_player_distance(4).

% Helper fuction to normalise movement (1 step at a time)
sign(X, 1) :- X > 0.
sign(X, -1) :- X < 0.
sign(X, 0) :- X =:= 0.

% Check is a location is already occupied
occupied(X,Y,Team,Role) :-
    player(OtherTeam, OtherRole, position(X,Y), _),
    (OtherTeam \= Team ; OtherRole \= Role).

% True if another player sits within min_player_distance of (X,Y) to prevent players from clustering too close together
too_close(X, Y, Team, Role) :-
    min_player_distance(D),
    DSq is D * D,
    player(Team, OtherRole, position(OX, OY), _),
    OtherRole \= Role,  % same team different role
    DX is OX - X,
    DY is OY - Y,
    DistSq is DX*DX + DY*DY,
    DistSq < DSq.

% Prevent players from overlapping
free(Team, Role, X, Y) :-
    within_zone(Team, Role, X, Y),
    \+ too_close(X, Y, Team, Role).

% Try move logic
% 1. Try moving diagonally towards the ball
try_move(Team, Role, X, Y, DX, DY, NewX, NewY) :-
    DX \= 0, DY \= 0,
    NX is X + DX,
    NY is Y + DY,
    free(Team, Role, NX, NY),
    NewX = NX,
    NewY = NY, !.
% 2. If 1. fails, try moving on the X-axis only
try_move(Team, Role, X, Y, DX, _, NewX, NewY) :-
    DX \= 0,
    NX is X + DX, NY is Y,
    free(Team, Role, NX, NY),
    NewX = NX, NewY = NY, !.
% 3. If 1. and 2. fail, try moving on the Y-axis only
try_move(Team, Role, X, Y, _, DY, NewX, NewY) :-
    DY \= 0,
    NX is X, NY is Y + DY,
    free(Team, Role, NX, NY),
    NewX = NX, NewY = NY, !.

% Players moving towards ball
% 1. When stamina > 0
move_towards_ball(Team, Role) :-
    player(Team, Role, position(X1, Y1), stamina(S)),
    S > 0, % Check stamina
    ball(position(X2, Y2)),
    XDiff is X2 - X1,
    YDiff is Y2 - Y1,
    sign(XDiff, DX),
    sign(YDiff, DY),
    (try_move(Team, Role, X1, Y1, DX, DY, NewX, NewY) ->
        NewS is S - 1,
        retract(player(Team, Role, position(X1, Y1), stamina(S))),
        assertz(player(Team, Role, position(NewX, NewY), stamina(NewS))),
        format('~w ~w moves to (~w, ~w) with stamina ~w~n', [Team, Role, NewX, NewY, NewS]);
        % If at zone boundary or location is occupied, dont move
        format('~w ~w stays at (~w, ~w) — blocked or zone boundary~n', [Team, Role, X1, Y1])).

% 2. When player is exhausted, they stay still and wait to be substituted
move_towards_ball(Team, Role) :-
    player(Team, Role, _, stamina(0)),
    format('~w ~w is too tired to move — waiting for substitution~n', [Team, Role]).

% Goalkeeper specific movements: can only move in Y direction
% 1. When goalkeepers stamina > 0
goalkeeper_track_ball(Team) :-
    player(Team, goalkeeper, position(X, Y), stamina(S)),
    S > 0,
    ball(position(_, BY)), % We only care about the Y position of the ball
    YDiff is BY - Y,
    ( YDiff =:= 0 ->
        % If Y position of the goalkeeper is the same as the ball, dont move
        format('~w goalkeeper is perfectly aligned with the ball at (~w, ~w)~n', [Team, X, Y]);
        % If Y direction is not the same, move up or down
        sign(YDiff, DY),
        NewY is Y + DY,
        (try_move(Team, goalkeeper, X, Y, 0, DY, NewX, NewY) ->
            NewS is S - 1,
            retract(player(Team, goalkeeper, position(X, Y), stamina(S))),
            assertz(player(Team, goalkeeper, position(X, NewY), stamina(NewS))),
            format('~w goalkeeper slides to (~w, ~w) to guard the goal (Stamina: ~w)~n', [Team, X, NewY, NewS]);               % If at zone boundary or location is occupied, dont move
            format('~w goalkeeper holds position at (~w, ~w)~n', [Team, X, Y]))).
% 2. When Goalkeeper is exhausted
goalkeeper_track_ball(Team) :-
    player(Team, goalkeeper, _, stamina(0)),
    format('~w goalkeeper is too tired to move!~n', [Team]).

% Kicking
% Kick power by role
kick_power(forward1, 6).
kick_power(forward2, 6).
kick_power(defender1, 4).
kick_power(defender2, 4).
kick_power(goalkeeper, 8).

% Kicking the ball towards the target goal
kick_ball(Team, Role) :-
    player(Team, Role, position(X1, Y1), stamina(S)),
    S > 0,
    ball(position(X2, Y2)),
    % Check if within 2 units
    abs(X1 - X2) =< 2,
    abs(Y1 - Y2) =< 2,
    goal_area(Team, MinX, GoalMaxX, MinY, GoalMaxY),
    % 1. Aim towards the opponent goal
    GoalX is (MinX + GoalMaxX) // 2,  % center X of goal box
    GoalY is (MinY + GoalMaxY) // 2,  % center Y of goal box
    XDiff is GoalX - X2,
    YDiff is GoalY - Y2,
    sign(XDiff, DX),
    sign(YDiff, DY),
    kick_power(Role,Power),
    % 2. Add randomness
    random_between(-1,1,RX),
    random_between(-1,1,RY),
    % 3. Move ball
    TempX is X2 + (DX * Power) + RX,
    TempY is Y2 + (DY * Power) + RY,
    field(size(FieldW, FieldH)),
    NewBallX is max(0,min(FieldW,TempX)),
    NewBallY is max(0,min(FieldH,TempY)),
    retract(ball(position(X2,Y2))),
    assertz(ball(position(NewBallX,NewBallY))),
    % 4. Reduce stamina
    NewS is max(0, S - 2),
    retract(player(Team, Role, position(X1, Y1), stamina(S))),
    assertz(player(Team, Role, position(X1, Y1), stamina(NewS))),
    format('~w ~w kicks the ball to (~w, ~w)~n', [Team, Role, NewBallX, NewBallY]).

% Find the outfield player closest to the ball who is within kicking range.
closest_kicker(Team, Role) :-
    ball(position(BX, BY)),
    findall(Dist-T-R,
            ( player(T, R, position(PX, PY), stamina(S)),
              S > 0, R \= goalkeeper,
              abs(PX - BX) =< 2, abs(PY - BY) =< 2,
              Dist is (PX - BX)*(PX - BX) + (PY - BY)*(PY - BY) ),
            Cands),
    Cands \= [],
    sort(Cands, [MinDist-_-_ | _]),                        % Find the minimum distance
    findall(T-R, member(MinDist-T-R, Cands), Tied),        % Find all players tied for closest
    random_member(Team-Role, Tied).                        % Randomly select one if there is a tie

% One kick attempt per round, by the closest eligible player.
attempt_kick :-
    closest_kicker(Team, Role),
    kick_ball(Team, Role), !.
attempt_kick.   % fallback — nobody close enough, no kick this round

% Goalkeeper Logic
% If ball is very close, goalkeeper catches it, the game resets
catch_ball(Team, Role) :-
    player(Team, Role, position(X, Y), stamina(S)),
    Role = goalkeeper,
    ball(position(BX, BY)),
    % Check if within 2 units
    abs(X - BX) =< 2,
    abs(Y - BY) =< 2,
    % 1. Ball reset to center
    retract(ball(position(BX, BY))),
    assertz(ball(position(50, 35))),
    format('===================================================~n'),
    format('~w ~w catches the ball at (~w, ~w)!~n', [Team, Role, X, Y]),
    format('RESETTING FIELD FORMATIONS...~n'),
    format('===================================================~n'),
    % 2. Players back to initial formation and get stamina boost
    apply_formations,
    !.

% ---------- 4. Goals ----------

winning_score(2).

% Goal area
goal_area(team1, 98, 100, 30, 40).
goal_area(team2, 0, 2, 30, 40).

% Check if the ball is inside a goal
ball_in_goal(Team) :-
    ball(position(BX, BY)),
    goal_area(Team, MinX, MaxX, MinY, MaxY),
    BX >= MinX,
    BX =< MaxX,
    BY >= MinY,
    BY =< MaxY.

% Update score for the team that scored
update_score(Team) :-
    retract(score(Team, OldScore)),
    NewScore is OldScore + 1,
    assertz(score(Team, NewScore)).

% Print current scoreboard
print_score :-
    score(team1, S1),
    score(team2, S2),
    format('  SCORE  |  team1: ~w  -  team2: ~w  |~n', [S1, S2]).

% Check if a team has reached the winning score
check_winner :-
    winning_score(W),
    score(Team, S),
    S >= W, !,
    assertz(game_over),
    format('===================================================~n'),
    format('*** ~w WINS THE MATCH! GAME OVER! ***~n', [Team]),
    format('===================================================~n').
check_winner.

% Set formations after a goal: scorer defends, other team attacks
set_roles_after_goal(ScoringTeam) :-
    ( ScoringTeam = team1 -> OtherTeam = team2 ; OtherTeam = team1 ),
    retractall(team_role(_, _)),
    assertz(team_role(ScoringTeam, defend)),
    assertz(team_role(OtherTeam, attack)),
    apply_formations.

% Check if a goal happens
check_goal :-
    ball_in_goal(Team),
    % 1. Update score
    update_score(Team),
    % 2. Print a message
    format('===================================================~n'),
    format('GOAL! ~w SCORES!~n', [Team]),
    print_score,
    % 3. Reset ball to the middle
    retract(ball(_)),
    assertz(ball(position(50,35))),
    % 4. Check for winner first (may set game_over), then reform if game continues
    check_winner,
    ( game_over ->
        true
    ;
        format('~w defends, other team attacks — Resetting Formations...~n', [Team]),
        set_roles_after_goal(Team)
    ),
    !.
% check_goal will be true no matter what
check_goal :- true.

% ---------- 5. Resting and recovery ----------

% PLayer is resting if they are > 20 units from the ball
is_resting(Team, Role) :-
    player(Team, Role, position(X, Y), _),
    ball(position(BX, BY)),
    (abs(X - BX) > 20;
    abs(Y - BY) > 20
    ).

% Recovery rate is different for each player
recovery_rate(goalkeeper, 10).
recovery_rate(defender1, 5).
recovery_rate(defender2, 5).
recovery_rate(forward1, 2).
recovery_rate(forward2, 2).

max_stamina(goalkeeper, 100).
max_stamina(defender1, 100).
max_stamina(defender2, 100).
max_stamina(forward1, 100).
max_stamina(forward2, 100).

% Recover stamina for players
% 1. When stamina < 100
recover_stamina(Team, Role) :-
    is_resting(Team,Role),
    player(Team, Role, position(X, Y), stamina(S)),
    recovery_rate(Role, R),
    max_stamina(Role, Max),
    S < Max,                    % only recover if not already full
    NewS is min(Max, S + R),    % cap recovery at 100
    retract(player(Team, Role, position(X, Y), stamina(S))),
    assertz(player(Team, Role, position(X, Y), stamina(NewS))),
    format('~w ~w recovers stamina to ~w~n', [Team, Role, NewS]).
% 2. When stamina is full
recover_stamina(Team, Role) :-
    player(Team, Role, _, stamina(S)),
    max_stamina(Role, Max),
    S >= Max.
% 3. When player is active
recover_stamina(Team, Role) :-
    \+ is_resting(Team, Role),
    player(Team, Role, _, stamina(_)),
    format('~w ~w is active — no stamina recovery~n', [Team, Role]).

% ---------- Bench recovery ----------
bench_max_stamina(100).
bench_recovery_rate(2).

recover_bench(Team, Slot) :-
    bench_player(Team, Slot, S),
    bench_max_stamina(Max),
    bench_recovery_rate(R),
    S < Max, !,
    NewS is min(Max, S + R),
    retract(bench_player(Team, Slot, S)),
    assertz(bench_player(Team, Slot, NewS)),
    format('~w bench ~w recovers stamina to ~w~n', [Team, Slot, NewS]).
recover_bench(_, _).

recover_bench_all :-
    recover_bench(team1, sub1),
    recover_bench(team1, sub2),
    recover_bench(team2, sub1),
    recover_bench(team2, sub2).

count_active_outfielders(N) :-
    findall(1,
            (player(_, R, _, stamina(S)), R \= goalkeeper, S > 0),
            L),
    length(L, N).

nobody_can_reach_ball :-
    ball(position(BX, BY)),
    \+ ( player(_, Role, position(PX, PY), stamina(S)),
         S > 0, Role \= goalkeeper,
         abs(PX - BX) =< 15, abs(PY - BY) =< 15 ).

deadlock_detected :-
    count_active_outfielders(N), N =< 2, !.
deadlock_detected :-
    nobody_can_reach_ball.

timeout_recovery :-
    deadlock_detected, !,
    format('===================================================~n'),
    format('!!! REFEREE TIMEOUT - DEADLOCK DETECTED !!!~n'),
    format('Water break. Everyone recovers to 40 stamina.~n'),
    format('===================================================~n'),
    timeout_recovery_force,
    retractall(ball(_)),
    assertz(ball(position(50, 35))).
timeout_recovery.

timeout_recovery_force :-
    findall(pdata(T, R, Pos), player(T, R, Pos, _), Players),
    retractall(player(_, _, _, _)),
    restore_timeout(Players).

check_ball_stuck :-
    ball(position(BX, BY)),
    ( last_ball(position(LBX, LBY)), BX =:= LBX, BY =:= LBY
    -> retract(stuck_counter(C)),
       NewC is C + 1,
       assertz(stuck_counter(NewC)),
       ( NewC >= 8 ->
           format('!!! BALL STUCK FOR 8 ROUNDS - FORCING RESET !!!~n'),
           retract(ball(_)), assertz(ball(position(50, 35))),
           retractall(stuck_counter(_)), assertz(stuck_counter(0)),
           retractall(last_ball(_)),
           timeout_recovery_force
       ;   true )
    ;  retractall(last_ball(_)),
       assertz(last_ball(position(BX, BY))),
       retractall(stuck_counter(_)),
       assertz(stuck_counter(0))
    ).
% ---------- 6. Substitutions ----------

% Tracks how many substitutions each team has used
substitutions(team1, 0).
substitutions(team2, 0).

% Each team has 2 substitute players
% max_substitutions(2). %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

% Substitution logic
% Find the bench player with highest stamina (must be > 0)
find_best_bench(Team, Slot, Stamina) :-
    findall(S-SL, bench_player(Team, SL, S), Pairs),
    Pairs \= [],
    sort(0, @>=, Pairs, [Stamina-Slot|_]),
    Stamina > 0.

% 1. Field player exhausted AND bench has someone ready → swap
handle_substitution(Team, Role) :-
    player(Team, Role, position(X, Y), stamina(0)),
    find_best_bench(Team, BestSlot, BestStamina), !,
    max_stamina(Role, RoleMax),
    InStamina is min(BestStamina, RoleMax),
    % Swap: field player → bench at 0, bench player → field slot
    retract(bench_player(Team, BestSlot, BestStamina)),
    assertz(bench_player(Team, BestSlot, 0)),
    retract(player(Team, Role, position(X, Y), stamina(0))),
    assertz(player(Team, Role, position(X, Y), stamina(InStamina))),
    % Counter (unlimited — display only)
    retract(substitutions(Team, Count)),
    NewCount is Count + 1,
    assertz(substitutions(Team, NewCount)),
    format('SUBSTITUTION: ~w ~w <- bench ~w (stamina: ~w/~w, total subs: ~w)~n',
           [Team, Role, BestSlot, InStamina, RoleMax, NewCount]).

% 2. Field player exhausted but bench not ready (all at 0) → wait
handle_substitution(Team, Role) :-
    player(Team, Role, _, stamina(0)),
    format('~w ~w exhausted — bench not ready yet!~n', [Team, Role]).

% 3. Player still has stamina → no action
handle_substitution(Team, Role) :-
    player(Team, Role, _, stamina(S)),
    S > 0, !.

% Checks if any player needs to be substituted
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

% ---------- 7. Teams and Formatio ----------
% Restoring stamina
% 1. Base case
restore_and_boost_stamina([]).
% 2. Recursive case
restore_and_boost_stamina([stamina_data(Team, Role, OldS) | Rest]) :-
    max_stamina(Role, Max),
    NewS is min(Max, OldS + 10),
    retract(player(Team, Role, Pos, _)),
    assertz(player(Team, Role, Pos, stamina(NewS))),
    format('~w ~w recovers +10 stamina (Now: ~w/~w) after goal!~n', [Team, Role, NewS, Max]),
    restore_and_boost_stamina(Rest).

% Formation system
apply_formations :-
    % 1. Collect all players satmina into a list
    findall(stamina_data(Team, Role, S), player(Team, Role, _, stamina(S)), OldStamina),
    % 2. Reset players and zones
    retractall(player(_, _, _, _)),
    retractall(zone(_, _, _, _, _, _)),
    % 3. Restore stamina with +10 boost
    team_role(team1, Role1), setup_team1(Role1),
    team_role(team2, Role2), setup_team2(Role2),
    restore_and_boost_stamina(OldStamina).

random_kickoff :-
    retractall(team_role(_, _)),
    random_member(Starter, [team1, team2]),
    ( Starter = team1 -> Other = team2 ; Other = team1 ),
    assertz(team_role(Starter, attack)),
    assertz(team_role(Other, defend)),
    format('COIN TOSS: ~w kicks off (attack), ~w defends~n', [Starter, Other]),
    apply_formations.

% Swap team role (Attack <--> Defend)
swap_roles :-
    team_role(team1, Role1),
    team_role(team2, Role2),
    retractall(team_role(_, _)),
    assertz(team_role(team1, Role2)),
    assertz(team_role(team2, Role1)),
    apply_formations.

% Team setups
% Team1
setup_team1(attack) :-
    assertz(player(team1, goalkeeper, position(2, 35), stamina(100))),
    assertz(player(team1, defender1, position(24, 35), stamina(100))),
    assertz(player(team1, defender2, position(38, 22), stamina(100))),
    assertz(player(team1, forward1, position(38, 47), stamina(150))),
    assertz(player(team1, forward2, position(50, 35), stamina(150))),
    assertz(zone(team1, goalkeeper, 0, 20, 0, 70)),
    assertz(zone(team1, defender1, 0, 60, 0, 70)),
    assertz(zone(team1, defender2, 0, 60, 0, 70)),
    assertz(zone(team1, forward1, 25, 100, 0, 70)),
    assertz(zone(team1, forward2, 25, 100, 0, 70)).
setup_team1(defend) :-
    assertz(player(team1, goalkeeper, position(2, 35), stamina(100))),
    assertz(player(team1, defender1, position(21, 47), stamina(100))),
    assertz(player(team1, defender2, position(21, 23), stamina(100))),
    assertz(player(team1, forward1, position(37, 47), stamina(150))),
    assertz(player(team1, forward2, position(37, 23), stamina(150))),
    assertz(zone(team1, goalkeeper, 0, 20, 0, 70)),
    assertz(zone(team1, defender1, 0, 60, 0, 70)),
    assertz(zone(team1, defender2, 0, 60, 0, 70)),
    assertz(zone(team1, forward1, 25, 100, 0, 70)),
    assertz(zone(team1, forward2, 25, 100, 0, 70)).
% Team2
setup_team2(defend) :-
    assertz(player(team2, goalkeeper, position(98, 35), stamina(100))),
    assertz(player(team2, defender1, position(79, 47), stamina(100))),
    assertz(player(team2, defender2, position(79, 23), stamina(100))),
    assertz(player(team2, forward1, position(63, 47), stamina(150))),
    assertz(player(team2, forward2, position(63, 23), stamina(150))),
    assertz(zone(team2, goalkeeper, 80, 100, 0, 70)),
    assertz(zone(team2, defender1, 40, 100, 0, 70)),
    assertz(zone(team2, defender2, 40, 100, 0, 70)),
    assertz(zone(team2, forward1, 0, 75, 0, 70)),
    assertz(zone(team2, forward2, 0, 75, 0, 70)).
setup_team2(attack) :-
    assertz(player(team2, goalkeeper, position(98, 35), stamina(100))),
    assertz(player(team2, defender1, position(76, 35), stamina(100))),
    assertz(player(team2, defender2, position(62, 22), stamina(100))),
    assertz(player(team2, forward1, position(62, 47), stamina(150))),
    assertz(player(team2, forward2, position(50, 35), stamina(150))),
    assertz(zone(team2, goalkeeper, 80, 100, 0, 70)),
    assertz(zone(team2, defender1, 40, 100, 0, 70)),
    assertz(zone(team2, defender2, 40, 100, 0, 70)),
    assertz(zone(team2, forward1, 0, 75, 0, 70)),
    assertz(zone(team2, forward2, 0, 75, 0, 70)).

% ---------- 8. Main Game Loop ----------
% Simulate one round of the game
simulate_round :-
    % 1. Check goal from previous kick_ball
    check_goal,
    timeout_recovery,  % Check for timeout deadlock
    check_ball_stuck,
    % 2. Movement
    format('===================================================~n'),
    format('Player Movements~n'),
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
    % 3. Kicking attempts
    attempt_kick,
    % 4. Goalkeeper catches
    (catch_ball(team1, goalkeeper) ; true),
    (catch_ball(team2, goalkeeper) ; true),
    % 5. stamina recovery
    format('----------------------------------------------------~n'),
    format('Player Stamina~n'),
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
    recover_bench_all,
    check_substitutions,
    % 6. Report ball status
    ball(position(BX, BY)),
    format('Ball is now at (~w, ~w)~n', [BX, BY]).

start(N) :-
    format('==================================================~n'),
    format('MATCH START: Initializing Formations...~n'),
    format('==================================================~n'),
    retractall(score(_, _)),
    assertz(score(team1, 0)),
    assertz(score(team2, 0)),
    retractall(substitutions(_, _)),
    assertz(substitutions(team1, 0)),
    assertz(substitutions(team2, 0)),
    retractall(game_over),

    random_kickoff,
    
    run_simulation(N),
    format('==================================================~n'),
    format('FULL TIME!~n'),
    print_score,
    format('==================================================~n').

% Run Simulation
% 1. Base case: no rounds left
run_simulation(0) :- !.
% 2. Base case: a team has won
run_simulation(_) :- game_over, !.
% 3. Recursive case
run_simulation(N) :-
    N > 0,
    simulate_round,
    NextN is N - 1,
    run_simulation(NextN).
