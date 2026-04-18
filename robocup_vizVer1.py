"""
RoboCup Simulation Visualizer
Requires: pip install pyswip pygame
Place this file in the same directory as your soccer.pl file.
"""

import pygame
import sys
import time
import os
import math
import random

# ── Try to import pyswip ──────────────────────────────────────────────────────
try:
    from pyswip import Prolog
    PYSWIP_AVAILABLE = True
except ImportError:
    PYSWIP_AVAILABLE = False
    print("[WARNING] pyswip not found. Running in DEMO mode with simulated data.")

# ══════════════════════════════════════════════════════════════════════════════
#  CONSTANTS & THEME
# ══════════════════════════════════════════════════════════════════════════════

# Window / layout
WINDOW_W       = 1200
WINDOW_H       = 780
FIELD_MARGIN_L = 60
FIELD_MARGIN_T = 100
FIELD_W        = 1000
FIELD_H        = 580
PANEL_H        = 80

# Field logical dimensions (from Prolog)
LOGIC_W = 100
LOGIC_H = 70

# Colour palette  — dark stadium aesthetic
C_BG            = (10,  14,  22)
C_FIELD         = (28,  90,  42)
C_FIELD_DARK    = (24,  78,  36)
C_LINE          = (220, 230, 210)
C_TEAM1         = (255, 200,  40)   # gold
C_TEAM1_DARK    = (180, 130,  10)
C_TEAM2         = (70,  160, 255)   # electric blue
C_TEAM2_DARK    = (30,  90,  180)
C_GK1           = (255, 100,  60)   # orange goalkeeper
C_GK2           = (180,  60, 255)   # violet goalkeeper
C_BALL          = (240, 240, 240)
C_BALL_SHADOW   = (150, 150, 150)
C_SHADOW        = (0,   0,   0,  80)
C_TEXT          = (230, 230, 220)
C_TEXT_DIM      = (120, 130, 140)
C_PANEL_BG      = (16,  20,  30)
C_GOLD          = (255, 200,  40)
C_GOAL1         = (255, 200,  40, 120)
C_GOAL2         = (70,  160, 255, 120)
C_STAMINA_HIGH  = (80,  220, 100)
C_STAMINA_MID   = (240, 180,  40)
C_STAMINA_LOW   = (220,  60,  60)

# Sizes
PLAYER_R   = 14
GK_R       = 16
BALL_R     = 10
FONT_SMALL = 16
FONT_MED   = 20
FONT_BIG   = 28
FONT_TITLE = 36

# Simulation speed
DEFAULT_FPS     = 2          # rounds per second  (changeable via +/-)
MIN_FPS, MAX_FPS = 1, 10


# ══════════════════════════════════════════════════════════════════════════════
#  COORDINATE HELPERS
# ══════════════════════════════════════════════════════════════════════════════

def to_screen(lx, ly):
    """Convert logical (0-100, 0-70) → screen pixels."""
    sx = int(FIELD_MARGIN_L + (lx / LOGIC_W) * FIELD_W)
    sy = int(FIELD_MARGIN_T + (ly / LOGIC_H) * FIELD_H)
    return sx, sy


# ══════════════════════════════════════════════════════════════════════════════
#  PROLOG BRIDGE
# ══════════════════════════════════════════════════════════════════════════════

class PrologBridge:
    """Thin wrapper around pyswip; falls back to demo data if unavailable."""

    def __init__(self, pl_file="robocup_nine.pl"):
        self.available = PYSWIP_AVAILABLE and os.path.exists(pl_file)
        if self.available:
            self.prolog = Prolog()
            self.prolog.consult(pl_file)
            print(f"[OK] Loaded {pl_file}")
        else:
            if PYSWIP_AVAILABLE and not os.path.exists(pl_file):
                print(f"[WARNING] {pl_file} not found. Running in DEMO mode.")
            self.prolog = None
            self._demo_state = self._make_demo_state()

    # ── Public API ────────────────────────────────────────────────────────────

    def step(self):
        """Advance one simulation round."""
        if self.available:
            list(self.prolog.query("simulate_round"))
        else:
            self._advance_demo()

    def get_players(self):
        """Return list of dicts: team, role, x, y, stamina."""
        if self.available:
            results = []
            for sol in self.prolog.query("player(Team, Role, position(X,Y), stamina(S))"):
                results.append({
                    "team":    str(sol["Team"]),
                    "role":    str(sol["Role"]),
                    "x":       int(sol["X"]),
                    "y":       int(sol["Y"]),
                    "stamina": int(sol["S"]),
                })
            return results
        else:
            return self._demo_state["players"]

    def get_ball(self):
        """Return (x, y) of the ball."""
        if self.available:
            for sol in self.prolog.query("ball(position(X,Y))"):
                return int(sol["X"]), int(sol["Y"])
            return 50, 35
        else:
            return tuple(self._demo_state["ball"])

    def get_team_roles(self):
        """Return {team1: role, team2: role}."""
        if self.available:
            roles = {}
            for sol in self.prolog.query("team_role(Team, Role)"):
                roles[str(sol["Team"])] = str(sol["Role"])
            return roles
        else:
            return self._demo_state["roles"]

    def get_substitutions(self):
        """Return {team1: count, team2: count}."""
        if self.available:
            subs = {}
            for sol in self.prolog.query("substitutions(Team, Count)"):
                subs[str(sol["Team"])] = int(sol["Count"])
            return subs
        else:
            return {"team1": 0, "team2": 0}

    # ── Demo / fallback data ──────────────────────────────────────────────────

    def _make_demo_state(self):
        players = [
            {"team":"team1","role":"goalkeeper","x":2, "y":35,"stamina":100},
            {"team":"team1","role":"defender1", "x":24,"y":35,"stamina":90},
            {"team":"team1","role":"defender2", "x":38,"y":22,"stamina":85},
            {"team":"team1","role":"forward1",  "x":38,"y":47,"stamina":95},
            {"team":"team1","role":"forward2",  "x":50,"y":35,"stamina":80},
            {"team":"team2","role":"goalkeeper","x":98,"y":35,"stamina":100},
            {"team":"team2","role":"defender1", "x":84,"y":47,"stamina":88},
            {"team":"team2","role":"defender2", "x":84,"y":23,"stamina":92},
            {"team":"team2","role":"forward1",  "x":68,"y":47,"stamina":75},
            {"team":"team2","role":"forward2",  "x":68,"y":23,"stamina":70},
        ]
        return {
            "players": players,
            "ball": [50, 35],
            "roles": {"team1": "attack", "team2": "defend"},
            "round": 0,
        }

    def _advance_demo(self):
        st = self._demo_state
        st["round"] += 1
        bx, by = st["ball"]

        # Move ball randomly towards a goal
        bx += random.randint(-4, 6)
        by += random.randint(-3, 3)
        bx = max(0, min(100, bx))
        by = max(0, min(70, by))
        st["ball"] = [bx, by]

        # Move players vaguely towards ball
        for p in st["players"]:
            dx = bx - p["x"]
            dy = by - p["y"]
            if abs(dx) > 0: p["x"] += int(math.copysign(min(3, abs(dx)), dx))
            if abs(dy) > 0: p["y"] += int(math.copysign(min(3, abs(dy)), dy))
            p["x"] = max(0, min(100, p["x"]))
            p["y"] = max(0, min(70,  p["y"]))
            p["stamina"] = max(0, p["stamina"] - random.randint(0, 3))

        # Check demo goal
        if bx >= 98 and 30 <= by <= 40:
            st["ball"] = [50, 35]
            st["roles"] = {"team1": "defend", "team2": "attack"}
        elif bx <= 2 and 30 <= by <= 40:
            st["ball"] = [50, 35]
            st["roles"] = {"team1": "attack", "team2": "defend"}


# ══════════════════════════════════════════════════════════════════════════════
#  PARTICLE SYSTEM  (goal celebration / kick effects)
# ══════════════════════════════════════════════════════════════════════════════

class Particle:
    def __init__(self, x, y, colour):
        self.x = x
        self.y = y
        angle = random.uniform(0, 2 * math.pi)
        speed = random.uniform(2, 8)
        self.vx = math.cos(angle) * speed
        self.vy = math.sin(angle) * speed
        self.life = 1.0
        self.decay = random.uniform(0.02, 0.05)
        self.colour = colour
        self.r = random.randint(3, 7)

    def update(self):
        self.x += self.vx
        self.y += self.vy
        self.vy += 0.15  # gravity
        self.life -= self.decay

    def draw(self, surface):
        if self.life <= 0:
            return
        alpha = int(self.life * 255)
        col = (*self.colour[:3], alpha)
        surf = pygame.Surface((self.r*2, self.r*2), pygame.SRCALPHA)
        pygame.draw.circle(surf, col, (self.r, self.r), self.r)
        surface.blit(surf, (int(self.x) - self.r, int(self.y) - self.r))


class ParticleSystem:
    def __init__(self):
        self.particles = []

    def burst(self, x, y, colour, count=60):
        for _ in range(count):
            self.particles.append(Particle(x, y, colour))

    def update_and_draw(self, surface):
        self.particles = [p for p in self.particles if p.life > 0]
        for p in self.particles:
            p.update()
            p.draw(surface)


# ══════════════════════════════════════════════════════════════════════════════
#  RENDERER
# ══════════════════════════════════════════════════════════════════════════════

class Renderer:
    def __init__(self, screen):
        self.screen = screen
        pygame.font.init()
        self.font_s  = pygame.font.SysFont("monospace", FONT_SMALL, bold=False)
        self.font_m  = pygame.font.SysFont("monospace", FONT_MED,   bold=True)
        self.font_b  = pygame.font.SysFont("monospace", FONT_BIG,   bold=True)
        self.font_t  = pygame.font.SysFont("monospace", FONT_TITLE, bold=True)
        self._checkerboard = self._make_checkerboard()
        self._field_surf   = self._make_field_surface()

    # ── Background / Field ────────────────────────────────────────────────────

    def _make_checkerboard(self):
        """Pre-render alternating stripes for the grass."""
        surf = pygame.Surface((FIELD_W, FIELD_H))
        stripe_w = FIELD_W // 10
        for i in range(10):
            col = C_FIELD if i % 2 == 0 else C_FIELD_DARK
            pygame.draw.rect(surf, col, (i * stripe_w, 0, stripe_w, FIELD_H))
        return surf

    def _make_field_surface(self):
        surf = pygame.Surface((FIELD_W, FIELD_H), pygame.SRCALPHA)
        surf.blit(self._checkerboard, (0, 0))

        lw = 2   # line width
        lc = C_LINE

        def lp(lx, ly):   # logical → local surface coords
            return (int((lx / LOGIC_W) * FIELD_W),
                    int((ly / LOGIC_H) * FIELD_H))

        # Outer boundary
        pygame.draw.rect(surf, lc, (0, 0, FIELD_W, FIELD_H), lw)

        # Centre line
        pygame.draw.line(surf, lc, lp(50, 0), lp(50, 70), lw)

        # Centre circle
        cx, cy = lp(50, 35)
        r = int((10 / LOGIC_W) * FIELD_W)
        pygame.draw.circle(surf, lc, (cx, cy), r, lw)
        pygame.draw.circle(surf, lc, (cx, cy), 3)

        # Goal boxes (6-yard) — team1 left, team2 right
        # team1 goal area: x=98-100, y=30-40  → left side display x=0-2, y=30-40
        for gx1, gx2 in [(0, 10), (90, 100)]:
            pygame.draw.rect(surf, lc,
                (lp(gx1, 27)[0], lp(gx1, 27)[1],
                 lp(gx2, 27)[0] - lp(gx1, 27)[0],
                 lp(gx2, 43)[1] - lp(gx1, 27)[1]), lw)

        # Goals (net area)
        # Left goal (team2 scores here)
        gl_x, gl_y = lp(0, 30)
        gl_w = int((2 / LOGIC_W) * FIELD_W)
        gl_h = int((10 / LOGIC_H) * FIELD_H)
        goal_surf = pygame.Surface((gl_w, gl_h), pygame.SRCALPHA)
        goal_surf.fill((70, 160, 255, 60))
        surf.blit(goal_surf, (gl_x - gl_w, gl_y))
        pygame.draw.rect(surf, C_TEAM2, (gl_x - gl_w, gl_y, gl_w, gl_h), 3)

        # Right goal (team1 scores here)
        gr_x, gr_y = lp(98, 30)
        gr_w = int((2 / LOGIC_W) * FIELD_W)
        gr_h = int((10 / LOGIC_H) * FIELD_H)
        goal_surf2 = pygame.Surface((gr_w, gr_h), pygame.SRCALPHA)
        goal_surf2.fill((255, 200, 40, 60))
        surf.blit(goal_surf2, (gr_x, gr_y))
        pygame.draw.rect(surf, C_TEAM1, (gr_x, gr_y, gr_w, gr_h), 3)

        # Penalty spots
        for px in [12, 88]:
            pdot = lp(px, 35)
            pygame.draw.circle(surf, lc, pdot, 3)

        return surf

    def draw_field(self):
        self.screen.fill(C_BG)
        self.screen.blit(self._field_surf, (FIELD_MARGIN_L, FIELD_MARGIN_T))

    # ── Players ───────────────────────────────────────────────────────────────

    def _stamina_colour(self, s):
        if s >= 60: return C_STAMINA_HIGH
        if s >= 30: return C_STAMINA_MID
        return C_STAMINA_LOW

    def draw_player(self, p, show_label=True):
        sx, sy = to_screen(p["x"], p["y"])
        team   = p["team"]
        role   = p["role"]
        is_gk  = role == "goalkeeper"

        r = GK_R if is_gk else PLAYER_R

        # Outer glow
        glow_col = (C_GK1 if team == "team1" else C_GK2) if is_gk else \
                   (C_TEAM1 if team == "team1" else C_TEAM2)
        glow_surf = pygame.Surface((r*4, r*4), pygame.SRCALPHA)
        pygame.draw.circle(glow_surf, (*glow_col, 50), (r*2, r*2), r*2)
        self.screen.blit(glow_surf, (sx - r*2, sy - r*2))

        # Shadow
        shadow_surf = pygame.Surface((r*2+4, r*2+4), pygame.SRCALPHA)
        pygame.draw.ellipse(shadow_surf, (0, 0, 0, 80),
                            (2, r, r*2, r//2))
        self.screen.blit(shadow_surf, (sx - r + 2, sy))

        # Body
        body_col = (C_GK1 if team == "team1" else C_GK2) if is_gk else \
                   (C_TEAM1 if team == "team1" else C_TEAM2)
        dark_col = (C_TEAM1_DARK if team == "team1" else C_TEAM2_DARK)

        pygame.draw.circle(self.screen, dark_col, (sx+1, sy+1), r)
        pygame.draw.circle(self.screen, body_col,  (sx,   sy  ), r)

        # Shirt number / role initial
        short = {"goalkeeper":"GK","defender1":"D1","defender2":"D2",
                 "forward1":"F1","forward2":"F2"}.get(role, "?")
        lbl = self.font_s.render(short, True, C_BG)
        self.screen.blit(lbl, (sx - lbl.get_width()//2,
                                sy - lbl.get_height()//2))

        # Stamina bar  (drawn above player)
        bar_w = r * 2 + 4
        bar_h = 4
        bar_x = sx - bar_w // 2
        bar_y = sy - r - 10
        pygame.draw.rect(self.screen, (60, 60, 60), (bar_x, bar_y, bar_w, bar_h))
        fill_w = int((p["stamina"] / 100) * bar_w)
        pygame.draw.rect(self.screen, self._stamina_colour(p["stamina"]),
                         (bar_x, bar_y, fill_w, bar_h))

    def draw_ball(self, bx, by, pulse=0.0):
        sx, sy = to_screen(bx, by)
        # Shadow
        pygame.draw.ellipse(self.screen, (0, 0, 0, 120),
                            (sx - BALL_R + 3, sy + BALL_R - 3,
                             BALL_R * 2, BALL_R // 2))
        # Pulse ring
        if pulse > 0:
            pr = int(BALL_R + pulse * 12)
            ring_surf = pygame.Surface((pr*2+4, pr*2+4), pygame.SRCALPHA)
            alpha = int((1.0 - pulse) * 180)
            pygame.draw.circle(ring_surf, (255, 255, 255, alpha),
                               (pr+2, pr+2), pr, 2)
            self.screen.blit(ring_surf, (sx - pr - 2, sy - pr - 2))
        # Ball
        pygame.draw.circle(self.screen, (40, 40, 40), (sx+2, sy+2), BALL_R)
        pygame.draw.circle(self.screen, C_BALL, (sx, sy), BALL_R)
        # Pentagon pattern
        for i in range(5):
            angle = i * (2 * math.pi / 5) - math.pi / 2
            px = sx + int(math.cos(angle) * (BALL_R * 0.55))
            py = sy + int(math.sin(angle) * (BALL_R * 0.55))
            pygame.draw.circle(self.screen, (40, 40, 40), (px, py), 3)

    # ── HUD / Panels ──────────────────────────────────────────────────────────

    def draw_hud(self, round_num, fps, roles, subs, paused, demo_mode):
        # Top bar
        bar = pygame.Surface((WINDOW_W, FIELD_MARGIN_T - 4), pygame.SRCALPHA)
        bar.fill((*C_PANEL_BG, 230))
        self.screen.blit(bar, (0, 0))

        # Title
        title = self.font_t.render("⚽  ROBOCUP  SIMULATOR", True, C_GOLD)
        self.screen.blit(title, (WINDOW_W // 2 - title.get_width() // 2, 10))

        # Round
        rnd = self.font_m.render(f"ROUND  {round_num:04d}", True, C_TEXT)
        self.screen.blit(rnd, (30, 16))

        # Speed
        spd = self.font_m.render(f"SPEED  {fps}×", True, C_TEXT_DIM)
        self.screen.blit(spd, (30, 42))

        # Pause indicator
        if paused:
            p_lbl = self.font_m.render("[ PAUSED ]", True, (255, 80, 80))
            self.screen.blit(p_lbl, (WINDOW_W - 200, 16))

        # Demo mode badge
        if demo_mode:
            dm = self.font_s.render("DEMO MODE", True, (255, 140, 0))
            self.screen.blit(dm, (WINDOW_W - 140, 42))

        # Team info blocks
        for i, (team, colour, label_x) in enumerate([
            ("team1", C_TEAM1, 300),
            ("team2", C_TEAM2, WINDOW_W - 560),
        ]):
            role_str = roles.get(team, "?").upper()
            sub_str  = f"SUBS {subs.get(team,0)}/2"
            name_lbl = self.font_m.render(
                f"TEAM {'1' if team=='team1' else '2'}  [{role_str}]  {sub_str}",
                True, colour)
            self.screen.blit(name_lbl, (label_x, 22))

        # Bottom info bar
        bot = pygame.Surface((WINDOW_W, 36), pygame.SRCALPHA)
        bot.fill((*C_PANEL_BG, 200))
        self.screen.blit(bot, (0, WINDOW_H - 36))
        hints = ("SPACE=pause    ↑↓=speed    R=restart    Q=quit    "
                 "T=toggle labels")
        hint_lbl = self.font_s.render(hints, True, C_TEXT_DIM)
        self.screen.blit(hint_lbl, (WINDOW_W // 2 - hint_lbl.get_width() // 2,
                                     WINDOW_H - 28))

    def draw_goal_banner(self, team, alpha):
        if alpha <= 0:
            return
        col   = C_TEAM1 if team == "team1" else C_TEAM2
        surf  = pygame.Surface((WINDOW_W, 120), pygame.SRCALPHA)
        surf.fill((*col, int(alpha * 0.35)))
        self.screen.blit(surf, (0, WINDOW_H // 2 - 60))
        msg   = f"⚽  GOAL  —  {'TEAM 1' if team == 'team1' else 'TEAM 2'}  ⚽"
        lbl   = self.font_t.render(msg, True, (*col, int(alpha * 255)))
        lbl.set_alpha(int(alpha * 255))
        self.screen.blit(lbl, (WINDOW_W // 2 - lbl.get_width() // 2,
                                WINDOW_H // 2 - lbl.get_height() // 2))

    def draw_legend(self):
        """Small legend bottom-left."""
        items = [
            (C_TEAM1, "Team 1 (outfield)"),
            (C_GK1,   "Team 1 GK"),
            (C_TEAM2, "Team 2 (outfield)"),
            (C_GK2,   "Team 2 GK"),
            (C_BALL,  "Ball"),
        ]
        x0, y0 = FIELD_MARGIN_L + 8, FIELD_MARGIN_T + FIELD_H + 10
        for j, (col, txt) in enumerate(items):
            pygame.draw.circle(self.screen, col, (x0 + j * 180 + 8, y0 + 10), 7)
            lbl = self.font_s.render(txt, True, C_TEXT_DIM)
            self.screen.blit(lbl, (x0 + j * 180 + 22, y0 + 2))


# ══════════════════════════════════════════════════════════════════════════════
#  MAIN APP
# ══════════════════════════════════════════════════════════════════════════════

def main():
    pygame.init()
    screen = pygame.display.set_mode((WINDOW_W, WINDOW_H))
    pygame.display.set_caption("RoboCup Simulator  —  pyswip + pygame")
    clock   = pygame.time.Clock()

    bridge   = PrologBridge("robocup_nine.pl")
    renderer = Renderer(screen)
    particles = ParticleSystem()

    # State
    round_num   = 0
    fps         = DEFAULT_FPS
    paused      = False
    show_labels = True
    demo_mode   = not bridge.available

    # Ball animation
    prev_ball   = bridge.get_ball()
    ball_pulse  = 0.0       # 0→1 fade after kick

    # Goal flash
    goal_team   = None
    goal_alpha  = 0.0       # 1.0 = full, fades to 0

    # Timing
    ms_per_round = 1000 // fps
    last_step_t  = pygame.time.get_ticks()

    while True:
        dt = clock.tick(60)   # render at 60fps

        # ── Events ────────────────────────────────────────────────────────────
        for event in pygame.event.get():
            if event.type == pygame.QUIT:
                pygame.quit(); sys.exit()

            if event.type == pygame.KEYDOWN:
                if event.key in (pygame.K_q, pygame.K_ESCAPE):
                    pygame.quit(); sys.exit()
                elif event.key == pygame.K_SPACE:
                    paused = not paused
                elif event.key == pygame.K_UP:
                    fps = min(MAX_FPS, fps + 1)
                    ms_per_round = 1000 // fps
                elif event.key == pygame.K_DOWN:
                    fps = max(MIN_FPS, fps - 1)
                    ms_per_round = 1000 // fps
                elif event.key == pygame.K_r:
                    bridge   = PrologBridge("robocup_nine.pl")
                    round_num = 0
                    goal_team, goal_alpha = None, 0.0
                    particles = ParticleSystem()
                    demo_mode = not bridge.available
                elif event.key == pygame.K_t:
                    show_labels = not show_labels

        # ── Simulation step ───────────────────────────────────────────────────
        now = pygame.time.get_ticks()
        if not paused and (now - last_step_t) >= ms_per_round:
            last_step_t = now
            old_ball = bridge.get_ball()
            bridge.step()
            round_num += 1
            new_ball  = bridge.get_ball()

            # Detect kick (ball moved significantly)
            dx = abs(new_ball[0] - old_ball[0])
            dy = abs(new_ball[1] - old_ball[1])
            if dx + dy >= 3:
                ball_pulse = 1.0
                # Small burst at new ball position
                sx, sy = to_screen(*new_ball)
                particles.burst(sx, sy, (255, 255, 200), 20)

            # Detect goal (ball near either goal)
            bx, by = new_ball
            scored = None
            if bx >= 98 and 30 <= by <= 40:
                scored = "team1"
            elif bx <= 2 and 30 <= by <= 40:
                scored = "team2"
            if scored:
                goal_team  = scored
                goal_alpha = 1.0
                col = C_TEAM1 if scored == "team1" else C_TEAM2
                sx, sy = to_screen(*new_ball)
                particles.burst(sx, sy, col, 120)

        # ── Animations ────────────────────────────────────────────────────────
        ball_pulse  = max(0.0, ball_pulse  - 0.04)
        goal_alpha  = max(0.0, goal_alpha  - 0.008)

        # ── Draw ──────────────────────────────────────────────────────────────
        renderer.draw_field()
        particles.update_and_draw(screen)

        players = bridge.get_players()
        for p in players:
            renderer.draw_player(p, show_label=show_labels)

        bx, by = bridge.get_ball()
        renderer.draw_ball(bx, by, pulse=ball_pulse)

        roles = bridge.get_team_roles()
        subs  = bridge.get_substitutions()
        renderer.draw_hud(round_num, fps, roles, subs, paused, demo_mode)
        renderer.draw_goal_banner(goal_team, goal_alpha)
        renderer.draw_legend()

        pygame.display.flip()


if __name__ == "__main__":
    main()
