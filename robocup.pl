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
% ==========================================

% make them dynamic
:- dynamic ball/1.
:- dynamic player/4.

% --- STATIC ENVIRONMENT SETUP ---

% Define the soccer field dimensions (Width: 100, Height: 50)
field(size(100, 50)).

% Define the ball's initial position
ball(position(50, 25)).

% --- TEAM 1 (Starting on the left side) ---
player(team1, goalkeeper, position(5, 25), stamina(100)).
player(team1, defender, position(25, 25), stamina(100)).
player(team1, forward, position(45, 25), stamina(100)).

% --- TEAM 2 (Starting on the right side) ---
player(team2, goalkeeper, position(95, 25), stamina(100)).
player(team2, defender, position(75, 25), stamina(100)).
player(team2, forward, position(55, 25), stamina(100)).


% --- GOAL POSITIONS ---

% Team 1 attacks the right side of the field (X=100, Y=25)
goal_position(team1, position(100, 25)).

% Team 2 attacks the left side of the field (X=0, Y=25)
goal_position(team2, position(0, 25)).


% --- MOVEMENT LOGIC ---

% Helper function to normalize movement (1 step at a time)
sign(X, 1) :- X > 0.
sign(X, -1) :- X < 0.
sign(X, 0) :- X =:= 0.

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
    NewS is S - 1, % Deduct stamina
    
    retract(player(Team, Role, position(X1, Y1), stamina(S))), 
    assertz(player(Team, Role, position(NewX, NewY), stamina(NewS))), 
    format('~w ~w moves to (~w, ~w) with stamina ~w~n', [Team, Role, NewX, NewY, NewS]). 

% 2. Fallback rule if stamina is 0 (Player stays still)
move_towards_ball(Team, Role) :-
    player(Team, Role, position(X1, Y1), stamina(0)),
    format('~w ~w is too tired to move!~n', [Team, Role]).


% --- KICKING LOGIC ---

% Kick the ball towards the target goal
kick_ball(Team, Role) :-
    player(Team, Role, position(X1, Y1), stamina(S)),
    ball(position(X2, Y2)),
    
    % Check if within 10 units
    abs(X1 - X2) =< 10, 
    abs(Y1 - Y2) =< 10,
    
    goal_position(Team, position(GoalX, GoalY)),
    
    XDiff is GoalX - X2,
    YDiff is GoalY - Y2,
    sign(XDiff, DX),
    sign(YDiff, DY),
    
    NewBallX is X2 + DX,
    NewBallY is Y2 + DY,
    
    retract(ball(position(X2, Y2))),
    assertz(ball(position(NewBallX, NewBallY))),
    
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
    assertz(ball(position(50, 25))),
    
    format('~w ~w catches the ball at (~w, ~w) and resets it!~n', [Team, Role, X, Y]).


% --- MAIN GAME LOOP ---

% Simulate one round of the game
simulate_round :-
    % 1. Kicking attempts
    (kick_ball(team1, forward) ; kick_ball(team2, forward) ; true),
    
    % 2. Movement
    move_towards_ball(team1, forward),
    move_towards_ball(team1, defender),
    move_towards_ball(team2, forward),
    move_towards_ball(team2, defender),
    
    % 3. Goalkeeper catches
    (catch_ball(team1, goalkeeper) ; true),
    (catch_ball(team2, goalkeeper) ; true),
    
    % 4. Report ball status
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