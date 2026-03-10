% ==========================================
% ELEMENTARY ROBOCUP SIMULATION IN PROLOG
% ==========================================

% make them dynamic
:- dynamic ball/1.
:- dynamic player/4.

% --- STATIC ENVIRONMENT SETUP ---

% Define the soccer field dimensions (Width: 100, Height: 70)
field(size(100, 70)).

% Define the ball initial position
ball(position(50, 35)).

% Define zone
zone(team1, goalkeeper, 0, 15, 15, 55).
zone(team1, forward1, 40, 100, 0, 70). 
zone(team1, forward2, 40, 100, 0, 70). 
zone(team1, defender1, 0, 70, 0, 70).
zone(team1, defender2, 0, 70, 0, 70).


zone(team2, goalkeeper, 85, 100, 15, 55). 
zone(team2, forward1, 0, 60, 0, 70). 
zone(team2, forward2, 0, 60, 0, 70).
zone(team2, defender1, 30, 100, 0, 70).
zone(team2, defender2, 30, 100, 0, 70).

% If player is more than 20 units from ball -they are resting
is_resting(Team, Role) :-
    player(Team, Role, position(X, Y), _),
    ball(position(BX, BY)),
    abs(X - BX) > 20,
    abs(Y - BY) > 20.

% Succeeds -position is within the allowed zone 
within_zone(Team, Role, X, Y) :-
    zone(Team, Role, MinX, MaxX, MinY, MaxY),
    X >= MinX, X =< MaxX,
    Y >= MinY, Y =< MaxY.

% --- TEAM 1 (Starting on the left side) ---
player(team1, goalkeeper, position(5, 25), stamina(100)).
player(team1, defender1, position(25, 25), stamina(100)).
player(team1, defender2, position(25, 25), stamina(100)).
player(team1, forward1, position(45, 25), stamina(100)).
player(team1, forward2, position(45, 25), stamina(100)).


% --- TEAM 2 (Starting on the right side) ---
player(team2, goalkeeper, position(95, 25), stamina(100)).
player(team2, defender1, position(75, 25), stamina(100)).
player(team2, defender2, position(75, 25), stamina(100)).
player(team2, forward1, position(55, 25), stamina(100)).
player(team2, forward2, position(55, 25), stamina(100)).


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

check_goal :-
    ball_in_goal(team1),
    write('Team1 SCORES!'), nl,
    retract(ball(_)),
    assertz(ball(position(50,35))),
    !.

check_goal :-
    ball_in_goal(team2),
    write('Team2 SCORES!'), nl,
    retract(ball(_)),
    assertz(ball(position(50,35))),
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
    
    NewX is X1 + DX, 
    NewY is Y1 + DY, 

    % Zone check — enforces boundaries for ALL roles
    (   within_zone(Team, Role, NewX, NewY),
        \+ occupied(NewX, NewY)
    ->  % New position is legal — move and deduct stamina
        NewS is S - 1,
        retract(player(Team, Role, position(X1, Y1), stamina(S))),
        assertz(player(Team, Role, position(NewX, NewY), stamina(NewS))),
        format('~w ~w moves to (~w, ~w) with stamina ~w~n', [Team, Role, NewX, NewY, NewS])
    ;   % Outside allowed zone — player stays put
        format('~w ~w stays at (~w, ~w) — zone boundary~n', [Team, Role, X1, Y1])
    ).
   
% 2. Fallback rule if stamina is 0 (Player stays still)
move_towards_ball(Team, Role) :-
    player(Team, Role, _, stamina(0)),
    format('~w ~w is too tired to move!~n', [Team, Role]).
    

    
%-----------------------------------------KICK ZONE------------------------------------------------
%----- KICK FACT --------
% KICK POWER BY ROLE
kick_power(forward, 6).
kick_power(defender, 4).
kick_power(goalkeeper, 8).

% --- KICKING LOGIC ---

% Kick the ball towards the target goal
kick_ball(Team, Role) :-
    player(Team, Role, position(X1, Y1), stamina(_)),
    ball(position(X2, Y2)),
    
    % Check if within 10 units
    abs(X1 - X2) =< 10, 
    abs(Y1 - Y2) =< 10,
    
    goal_area(Team, MinX, MaxX, MinY, MaxY),
    
    GoalX is (MinX + MaxX) // 2,  % center X of goal box
    GoalY is (MinY + MaxY) // 2,  % center Y of goal box
    XDiff is GoalX - X2,
    YDiff is GoalY - Y2,
    sign(XDiff, DX),
    sign(YDiff, DY),

    kick_power(Role,Power),
    
    random_between(-1,1,RX),
    random_between(-1,1,RY),
    
    % NewBallX is X2 + DX,
    % NewBallY is Y2 + DY
    % retract(ball(positi * Power + RXon(X2, Y2))),
    % assertz(ball(positi * Power + RYo))

    TempX is X2 + (DX * Power) + RX,
    TempY is Y2 + (DY * Power) + RY,

    field(size(MaxX,MaxY)),
    NewBallX is max(0,min(MaxX,TempX)),
    NewBallY is max(0,min(MaxY,TempY)),

    retract(ball(position(X2,Y2))),
    assertz(ball(position(NewBallX,NewBallY))),
    format('~w ~w kicks the ball to (~w, ~w)~n', [Team, Role, NewBallX, NewBallY]).

    

% --- GOALKEEPER LOGIC ---

% Goalkeeper catches the ball if close enough
catch_ball(Team, Role) :-
    player(Team, Role, position(X, Y), stamina(_)),
    Role = goalkeeper,
    ball(position(BX, BY)),
    
    % Check if within 2 units
    abs(X - BX) =< 2,
    abs(Y - BY) =< 2,
    
    % Catch and reset to center
    retract(ball(position(BX, BY))),
    assertz(ball(position(50, 25))),
    
    format('~w ~w catches the ball at (~w, ~w) and resets it!~n', [Team, Role, X, Y]).


% --- MAIN GAME LOOP ---

% Simulate one round of the game
simulate_round :-

    % 1. Check goal from previous kick_ball
    check_goal,

    % 2. Kicking attempts
    (kick_ball(team1, forward) ; kick_ball(team2, forward) ; true),
    
    % 3. Movement
    move_towards_ball(team1, goalkeeper),
    move_towards_ball(team1, forward1),
    move_towards_ball(team1, forward2),
    move_towards_ball(team1, defender1),
    move_towards_ball(team1, defender2),
    move_towards_ball(team2, goalkeeper),
    move_towards_ball(team2, forward1),
    move_towards_ball(team2, forward2),
    move_towards_ball(team2, defender1),
    move_towards_ball(team2, defender2),
    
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
    
    % 6. Report ball status
    ball(position(BX, BY)),
    format('Ball is now at (~w, ~w)~n', [BX, BY]).

% Base case to stop the simulation
run_simulation(0). 

% Recursive case to run N rounds
run_simulation(N) :- 
    N > 0,
    simulate_round,
    NextN is N - 1,
    run_simulation(NextN).