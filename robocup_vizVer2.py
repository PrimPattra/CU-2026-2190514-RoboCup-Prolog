"""
RoboCup Simulation Visualizer
Requires: pip install pyswip pygame
Place this file in the same directory as your soccer.pl file.
"""

import pygame
import sys
import os
import math
import random

# ── Try to import pyswi ──────────────────────────────────────────────────────
try:
    from pyswip import Prolog
    PYSWIP_AVAILABLE = True
except ImportError:
    PYSWIP_AVAILABLE = False
    print("[WARNING] pyswip not found. Running in DEMO mode.")

# ══════════════════════════════════════════════════════════════════════════════
#  CONSTANTS
# ══════════════════════════════════════════════════════════════════════════════

WINDOW_W        = 1200
WINDOW_H        = 760
FIELD_MARGIN_L  = 70
FIELD_MARGIN_T  = 90
FIELD_W         = 1060
FIELD_H         = 560
LOGIC_W, LOGIC_H = 100, 70

# Colours
C_BG           = (12, 16, 24)
C_FIELD        = (34, 100, 48)
C_FIELD_ALT    = (30,  88, 42)
C_LINE         = (215, 225, 205)
C_TEAM1        = (255, 210,  45)
C_TEAM1_RIM    = (200, 155,  10)
C_TEAM2        = (65,  155, 255)
C_TEAM2_RIM    = (25,   90, 190)
C_GK1          = (255,  95,  55)
C_GK2          = (185,  65, 255)
C_BALL         = (245, 245, 245)
C_PANEL        = (14,  18,  28)
C_TEXT         = (225, 225, 215)
C_DIM          = (110, 120, 135)
C_GOLD         = (255, 205,  40)
C_S_HI         = (75,  215,  95)
C_S_MID        = (240, 175,  40)
C_S_LOW        = (220,  55,  55)

# Sizes  — smaller circles
PLAYER_R = 9
GK_R     = 11
BALL_R   = 7

DEFAULT_FPS    = 2
MIN_FPS        = 1
MAX_FPS        = 10


# ══════════════════════════════════════════════════════════════════════════════
#  HELPERS
# ══════════════════════════════════════════════════════════════════════════════

def to_screen(lx, ly):
    sx = int(FIELD_MARGIN_L + (lx / LOGIC_W) * FIELD_W)
    sy = int(FIELD_MARGIN_T + (ly / LOGIC_H) * FIELD_H)
    return sx, sy


def stamina_col(s):
    if s >= 60: return C_S_HI
    if s >= 30: return C_S_MID
    return C_S_LOW

def nearest_player(bx, by, players):
    best, best_d = None, float("inf")
    for p in players:
        d = (p["x"] - bx)**2 + (p["y"] - by)**2
        if d < best_d:
            best_d, best = d, p
    return best

# ══════════════════════════════════════════════════════════════════════════════
#  PARTICLES
# ══════════════════════════════════════════════════════════════════════════════

class Particle:
    def __init__(self, x, y, col):
        angle = random.uniform(0, 2 * math.pi)
        spd   = random.uniform(2, 9)
        self.x, self.y   = float(x), float(y)
        self.vx, self.vy = math.cos(angle)*spd, math.sin(angle)*spd
        self.life  = 1.0
        self.decay = random.uniform(0.025, 0.055)
        self.col   = col
        self.r     = random.randint(2, 5)

    def update(self):
        self.x  += self.vx
        self.y  += self.vy
        self.vy += 0.18
        self.life -= self.decay

    def draw(self, surf):
        if self.life <= 0: return
        a   = int(self.life * 255)
        tmp = pygame.Surface((self.r*2, self.r*2), pygame.SRCALPHA)
        pygame.draw.circle(tmp, (*self.col[:3], a), (self.r, self.r), self.r)
        surf.blit(tmp, (int(self.x)-self.r, int(self.y)-self.r))


class Particles:
    def __init__(self): self.pool = []

    def burst(self, x, y, col, n=60):
        for _ in range(n): self.pool.append(Particle(x, y, col))

    def tick(self, surf):
        self.pool = [p for p in self.pool if p.life > 0]
        for p in self.pool:
            p.update(); p.draw(surf)

# ══════════════════════════════════════════════════════════════════════════════
#  NOTIFICATIONS
# ══════════════════════════════════════════════════════════════════════════════

class Notification:
    def __init__(self, text, color, duration_ms=1800):
        self.text     = text
        self.color    = color
        self.start    = pygame.time.get_ticks()
        self.duration = duration_ms

    def life(self):
        elapsed = pygame.time.get_ticks() - self.start
        return max(0.0, 1.0 - elapsed / self.duration)


class Notifications:
    MAX = 4

    def __init__(self):
        self.items = []

    def push(self, text, color):
        self.items.append(Notification(text, color))
        if len(self.items) > self.MAX:
            self.items.pop(0)

    def draw(self, surf, font):
        self.items = [n for n in self.items if n.life() > 0]
        x = WINDOW_W - 24
        y = FIELD_MARGIN_T + 12
        for n in self.items:
            alpha = int(n.life() * 255)
            lbl = font.render(n.text, True, n.color)
            lbl.set_alpha(alpha)
            pad_x, pad_y = 10, 5
            w = lbl.get_width() + pad_x*2
            h = lbl.get_height() + pad_y*2
            bg = pygame.Surface((w, h), pygame.SRCALPHA)
            bg.fill((0, 0, 0, int(alpha * 0.65)))
            pygame.draw.rect(bg, (*n.color, alpha), (0, 0, w, h), 2)
            surf.blit(bg,  (x - w, y))
            surf.blit(lbl, (x - w + pad_x, y + pad_y))
            y += h + 4


# ════════════════════════════════════════════════════════════════════════════
#  PROLOG BRIDGE
# ════════════════════════════════════════════════════════════════════════════

class PrologBridge:
    def __init__(self, pl="soccer.pl"):
        print("\n=== DEBUG INFO ===")
        print("1. Current Working Directory:", os.getcwd())
        
        # หา Path ของไฟล์ Python ปัจจุบัน
        base_dir = os.path.dirname(os.path.abspath(__file__))
        print("2. Script Directory:", base_dir)
        
        # ประกอบร่าง Path ของไฟล์ soccer.pl
        pl_path = os.path.join(base_dir, pl)
        print("3. Target Prolog File:", pl_path)
        
        # ตรวจสอบว่าไฟล์มีอยู่จริงไหม
        file_exists = os.path.exists(pl_path)
        print("4. File Exists?:", file_exists)
        print("5. Pyswip Available?:", PYSWIP_AVAILABLE)
        print("==================\n")
        
        # เตรียม Path ให้ Prolog (ต้องใช้ Forward Slash)
        pl_path_prolog = pl_path.replace("\\", "/")
        
        self.ok = PYSWIP_AVAILABLE and file_exists
        
        self.starter = None  # who kicked off

        if self.ok:
            try:
                self.pl = Prolog()
                self.pl.consult(pl_path_prolog)
                print(f"[OK] Successfully Loaded {pl_path_prolog}")

                list(self.pl.query("random_kickoff"))
                for s in self.pl.query("team_role(Team, attack)"):
                    self.starter = str(s["Team"])
                print(f"[OK] Coin toss done — {self.starter} kicks off.")

            except Exception as e:
                print(f"[ERROR] Prolog consult failed: {e}")
                self.ok = False

        if not self.ok:
            print(f"[WARN] Running in DEMO mode")
            self.pl   = None
            self._demo = self._init_demo()
            # Pick a random starter for demo mode too
            self.starter = random.choice(["team1", "team2"])
            other = "team2" if self.starter == "team1" else "team1"
            self._demo["roles"] = {self.starter: "attack", other: "defend"}

    # ── public ────────────────────────────────────────────────────────────────
    def step(self):
        if self.ok: list(self.pl.query("once(simulate_round)"))
        else:       self._demo_step()

    def players(self):
        if self.ok:
            return [{"team": str(s["Team"]), "role": str(s["Role"]),
                     "x": int(s["X"]), "y": int(s["Y"]), "stamina": int(s["S"])}
                    for s in self.pl.query(
                        "player(Team,Role,position(X,Y),stamina(S))")]
        return self._demo["players"]

    def ball(self):
        if self.ok:
            for s in self.pl.query("ball(position(X,Y))"):
                return int(s["X"]), int(s["Y"])
            return 50, 35
        return tuple(self._demo["ball"])

    def roles(self):
        if self.ok:
            r = {}
            for s in self.pl.query("team_role(Team,Role)"):
                r[str(s["Team"])] = str(s["Role"])
            return r
        return self._demo["roles"]

    def subs(self):
        if self.ok:
            d = {}
            for s in self.pl.query("substitutions(Team,Count)"):
                d[str(s["Team"])] = int(s["Count"])
            return d
        return {"team1": 0, "team2": 0}

    def bench(self):
        if self.ok:
            d = {"team1": [], "team2": []}
            for s in self.pl.query("bench_player(Team,Slot,S)"):
                d[str(s["Team"])].append(
                    {"slot": str(s["Slot"]), "stamina": int(s["S"])})
            for t in d:
                d[t].sort(key=lambda x: x["slot"])  # sub1, sub2 เรียงคงที่
            return d
        # demo fallback
        return {"team1": [{"slot":"sub1","stamina":100},{"slot":"sub2","stamina":100}],
                "team2": [{"slot":"sub1","stamina":100},{"slot":"sub2","stamina":100}]}

    # ── demo ──────────────────────────────────────────────────────────────────
    def _init_demo(self):
        return {
            "players": [
                {"team":"team1","role":"goalkeeper","x": 2,"y":35,"stamina":100},
                {"team":"team1","role":"defender1", "x":24,"y":35,"stamina": 90},
                {"team":"team1","role":"defender2", "x":38,"y":22,"stamina": 85},
                {"team":"team1","role":"forward1",  "x":38,"y":47,"stamina": 95},
                {"team":"team1","role":"forward2",  "x":50,"y":35,"stamina": 80},
                {"team":"team2","role":"goalkeeper","x":98,"y":35,"stamina":100},
                {"team":"team2","role":"defender1", "x":84,"y":47,"stamina": 88},
                {"team":"team2","role":"defender2", "x":84,"y":23,"stamina": 92},
                {"team":"team2","role":"forward1",  "x":68,"y":47,"stamina": 75},
                {"team":"team2","role":"forward2",  "x":68,"y":23,"stamina": 70},
            ],
            "ball":  [50, 35],
            "roles": {"team1": "attack", "team2": "defend"},
        }

    def _demo_step(self):
        d  = self._demo
        bx, by = d["ball"]
        bx += random.randint(-4, 6)
        by += random.randint(-3, 3)
        bx  = max(0, min(100, bx))
        by  = max(0, min(70,  by))
        d["ball"] = [bx, by]

        for p in d["players"]:
            if p["role"] == "goalkeeper":
                p["x"] = 2 if p["team"] == "team1" else 98
                dy = by - p["y"]
                if abs(dy) > 0:
                    p["y"] += int(math.copysign(1, dy))
                p["y"] = max(30, min(40, p["y"]))
            else:
                dx = bx - p["x"]; dy = by - p["y"]
                if abs(dx) > 0: p["x"] += int(math.copysign(min(2, abs(dx)), dx))
                if abs(dy) > 0: p["y"] += int(math.copysign(min(2, abs(dy)), dy))
                p["x"] = max(0, min(100, p["x"]))
                p["y"] = max(0, min(70,  p["y"]))
            p["stamina"] = max(0, p["stamina"] - random.randint(0, 2))

        if bx >= 98 and 30 <= by <= 40:
            d["ball"]  = [50, 35]
            d["roles"] = {"team1": "defend", "team2": "attack"}
        elif bx <= 2 and 30 <= by <= 40:
            d["ball"]  = [50, 35]
            d["roles"] = {"team1": "attack", "team2": "defend"}

# ══════════════════════════════════════════════════════════════════════════════
#  RENDERER
# ══════════════════════════════════════════════════════════════════════════════

class Renderer:
    def __init__(self, screen):
        self.screen = screen
        pygame.font.init()
        self.f_s = pygame.font.SysFont("monospace", 13)
        self.f_m = pygame.font.SysFont("monospace", 18, bold=True)
        self.f_b = pygame.font.SysFont("monospace", 26, bold=True)
        self.f_t = pygame.font.SysFont("monospace", 34, bold=True)
        self._field = self._bake_field()

    # ── field ────────────────────────────────────────────────────────────────
    def _lp(self, lx, ly):
        return (int((lx / LOGIC_W) * FIELD_W),
                int((ly / LOGIC_H) * FIELD_H))

    def _bake_field(self):
        surf = pygame.Surface((FIELD_W, FIELD_H), pygame.SRCALPHA)

        # grass stripes
        sw = FIELD_W // 10
        for i in range(10):
            c = C_FIELD if i % 2 == 0 else C_FIELD_ALT
            pygame.draw.rect(surf, c, (i*sw, 0, sw, FIELD_H))

        lw = 2
        lc = C_LINE

        # outer border
        pygame.draw.rect(surf, lc, (0, 0, FIELD_W, FIELD_H), lw)

        # centre line & circle
        pygame.draw.line(surf, lc, self._lp(50, 0), self._lp(50, 70), lw)
        cx, cy = self._lp(50, 35)
        pygame.draw.circle(surf, lc, (cx, cy), int((10/LOGIC_W)*FIELD_W), lw)
        pygame.draw.circle(surf, lc, (cx, cy), 3)

        # penalty areas
        for x1, x2 in [(0, 16), (84, 100)]:
            p1 = self._lp(x1, 22); p2 = self._lp(x2, 48)
            pygame.draw.rect(surf, lc,
                (p1[0], p1[1], p2[0]-p1[0], p2[1]-p1[1]), lw)

        # goal nets — left (team2 scores here, blue) and right (team1 scores, gold)
        gw = int((3/LOGIC_W)*FIELD_W)
        gh = int((10/LOGIC_H)*FIELD_H)

        for side, col in [("left", C_TEAM2), ("right", C_TEAM1)]:
            net = pygame.Surface((gw, gh), pygame.SRCALPHA)
            fill_col = (65, 155, 255, 50) if side == "left" else (255, 210, 45, 50)
            net.fill(fill_col)
            for row in range(0, gh, 8):
                pygame.draw.line(net, (*C_LINE, 55), (0, row), (gw, row), 1)
            for col2 in range(0, gw, 8):
                pygame.draw.line(net, (*C_LINE, 55), (col2, 0), (col2, gh), 1)

            if side == "left":
                gx, gy = self._lp(0, 30)
                surf.blit(net, (gx, gy)) 
                pygame.draw.rect(surf, C_TEAM2, (gx, gy, gw, gh), 3)
            else:
                gx, gy = self._lp(97, 30)
                surf.blit(net, (gx, gy))
                pygame.draw.rect(surf, C_TEAM1, (gx, gy, gw, gh), 3)

        # penalty spots
        for px in [11, 89]:
            pygame.draw.circle(surf, lc, self._lp(px, 35), 3)

        return surf

    def draw_field(self):
        self.screen.fill(C_BG)
        self.screen.blit(self._field, (FIELD_MARGIN_L, FIELD_MARGIN_T))

    # ── goalkeeper zone highlight ─────────────────────────────────────────────
    def draw_gk_zones(self):
        """Faint highlight showing Y-only movement corridor for each GK."""
        for lx1, lx2, col in [(0, 4, C_GK1), (96, 100, C_GK2)]:
            p1 = to_screen(lx1, 30)
            p2 = to_screen(lx2, 40)
            s  = pygame.Surface((p2[0]-p1[0], p2[1]-p1[1]), pygame.SRCALPHA)
            s.fill((*col, 35))
            self.screen.blit(s, p1)

    # ── players ───────────────────────────────────────────────────────────────
    def draw_player(self, p):
        sx, sy = to_screen(p["x"], p["y"])
        team, role = p["team"], p["role"]
        is_gk = role == "goalkeeper"
        r     = GK_R if is_gk else PLAYER_R

        body = (C_GK1 if team == "team1" else C_GK2) if is_gk else \
               (C_TEAM1 if team == "team1" else C_TEAM2)
        rim  = C_TEAM1_RIM if team == "team1" else C_TEAM2_RIM

        # glow
        g = pygame.Surface((r*4, r*4), pygame.SRCALPHA)
        pygame.draw.circle(g, (*body, 40), (r*2, r*2), r*2)
        self.screen.blit(g, (sx-r*2, sy-r*2))

        # shadow + body
        pygame.draw.circle(self.screen, (0, 0, 0), (sx+2, sy+2), r)
        pygame.draw.circle(self.screen, rim,  (sx, sy), r)
        pygame.draw.circle(self.screen, body, (sx, sy), r-2)

        # role label
        short = {"goalkeeper":"GK","defender1":"D1","defender2":"D2",
                 "forward1":"F1","forward2":"F2"}.get(role, "?")
        lbl = self.f_s.render(short, True, (20, 20, 20))
        self.screen.blit(lbl, (sx - lbl.get_width()//2,
                                sy - lbl.get_height()//2))

        # stamina bar
        bw = r*2 + 6;  bh = 3
        bx = sx - bw//2;  by = sy - r - 7
        pygame.draw.rect(self.screen, (50, 50, 50), (bx, by, bw, bh))
        pygame.draw.rect(self.screen, stamina_col(p["stamina"]),
                         (bx, by, int((p["stamina"]/100)*bw), bh))

    # ── ball ─────────────────────────────────────────────────────────────────
    def draw_ball(self, bx, by, pulse=0.0):
        sx, sy = to_screen(bx, by)
        if pulse > 0:
            pr = int(BALL_R + pulse * 14)
            rs = pygame.Surface((pr*2+4, pr*2+4), pygame.SRCALPHA)
            pygame.draw.circle(rs, (255, 255, 255, int((1-pulse)*160)),
                               (pr+2, pr+2), pr, 2)
            self.screen.blit(rs, (sx-pr-2, sy-pr-2))
        pygame.draw.circle(self.screen, (30, 30, 30), (sx+2, sy+2), BALL_R)
        pygame.draw.circle(self.screen, C_BALL, (sx, sy), BALL_R)
        for i in range(5):
            a  = i*(2*math.pi/5) - math.pi/2
            px = sx + int(math.cos(a)*(BALL_R*0.52))
            py = sy + int(math.sin(a)*(BALL_R*0.52))
            pygame.draw.circle(self.screen, (50, 50, 50), (px, py), 2)

    def draw_bench_icon(self, x, y, stamina, team_col):
        """วาดไอคอนผู้เล่นเล็กๆ พร้อมหลอดสตามิน่าและตัวเลข"""
        # Head (วงกลม)
        pygame.draw.circle(self.screen, team_col, (x, y - 7), 4)
        pygame.draw.circle(self.screen, (0, 0, 0), (x, y - 7), 4, 1)
        # Body (สี่เหลี่ยมคางหมู)
        body = [(x - 6, y + 6), (x + 6, y + 6), (x + 4, y - 2), (x - 4, y - 2)]
        pygame.draw.polygon(self.screen, team_col, body)
        pygame.draw.polygon(self.screen, (0, 0, 0), body, 1)
        # Stamina bar
        bw, bh = 18, 3
        bx = x - bw // 2
        by = y + 9
        pygame.draw.rect(self.screen, (50, 50, 50), (bx, by, bw, bh))
        pygame.draw.rect(self.screen, stamina_col(stamina),
                        (bx, by, int((stamina / 100) * bw), bh))
        # ตัวเลขสตามิน่า
        num = self.f_s.render(str(stamina), True, C_TEXT)
        self.screen.blit(num, (x - num.get_width() // 2, by + 4))
        
    # ── HUD ──────────────────────────────────────────────────────────────────
    def draw_hud(self, rnd, fps, roles, subs, paused, demo, bench):
        bar = pygame.Surface((WINDOW_W, FIELD_MARGIN_T - 6), pygame.SRCALPHA)
        bar.fill((*C_PANEL, 235))
        self.screen.blit(bar, (0, 0))

        t = self.f_t.render("⚽  ROBOCUP  SIMULATOR", True, C_GOLD)
        self.screen.blit(t, (WINDOW_W//2 - t.get_width()//2, 8))

        self.screen.blit(self.f_m.render(f"ROUND {rnd:04d}", True, C_TEXT), (28, 14))
        self.screen.blit(self.f_m.render(f"SPEED {fps}x",   True, C_DIM),  (28, 40))

        if paused:
            self.screen.blit(self.f_m.render("[ PAUSED ]", True, (255,70,70)),(WINDOW_W-180, 14))
        if demo:
            self.screen.blit(self.f_s.render("DEMO MODE", True, (255,140,0)),(WINDOW_W-130, 42))

        for team, col, lx in [("team1",C_TEAM1,310),("team2",C_TEAM2,WINDOW_W-540)]:
            lbl = self.f_m.render(
                f"TEAM {'1' if team=='team1' else '2'}  "
                f"[{roles.get(team,'?').upper()}]  "
                f"SUBS {subs.get(team,0)}",
                True, col)
            self.screen.blit(lbl, (lx, 52))

            # --- วาดไอคอน bench 2 ตัวต่อจากป้าย SUBS ---
            icon_x = lx + lbl.get_width() + 20
            icon_y = 62
            for bp in bench.get(team, []):
                self.draw_bench_icon(icon_x, icon_y, bp["stamina"], col)
                icon_x += 32  # ระยะห่างระหว่างไอคอน

        bot = pygame.Surface((WINDOW_W, 32), pygame.SRCALPHA)
        bot.fill((*C_PANEL, 210))
        self.screen.blit(bot, (0, WINDOW_H-32))
        hl = self.f_s.render("SPACE=pause   UP/DOWN=speed   R=restart   Q=quit", True, C_DIM)
        self.screen.blit(hl, (WINDOW_W//2 - hl.get_width()//2, WINDOW_H-24))


    def draw_goal_banner(self, team, alpha):
        if alpha <= 0 or team is None: return
        col = C_TEAM1 if team == "team1" else C_TEAM2
        s   = pygame.Surface((WINDOW_W, 110), pygame.SRCALPHA)
        s.fill((*col, int(alpha*80)))
        self.screen.blit(s, (0, WINDOW_H//2-55))
        lbl = self.f_t.render(
            f"GOAL  --  {'TEAM 1' if team=='team1' else 'TEAM 2'}", True, col)
        lbl.set_alpha(int(alpha*255))
        self.screen.blit(lbl, (WINDOW_W//2-lbl.get_width()//2,
                                WINDOW_H//2-lbl.get_height()//2))

    def draw_winner_banner(self, winner):
        """Full-screen overlay showing the winning team. Stays visible permanently."""
        # Dark overlay over entire screen
        overlay = pygame.Surface((WINDOW_W, WINDOW_H), pygame.SRCALPHA)
        overlay.fill((0, 0, 0, 180))
        self.screen.blit(overlay, (0, 0))

        col = C_TEAM1 if winner == "team1" else C_TEAM2

        # Winner card (centered box)
        box_w, box_h = 600, 280
        box_x = WINDOW_W // 2 - box_w // 2
        box_y = WINDOW_H // 2 - box_h // 2

        # Card background
        card = pygame.Surface((box_w, box_h), pygame.SRCALPHA)
        card.fill((*C_PANEL, 240))
        self.screen.blit(card, (box_x, box_y))

        # Gold accent border
        pygame.draw.rect(self.screen, C_GOLD, (box_x, box_y, box_w, box_h), 4)

        # "FULL TIME" label
        ft = self.f_m.render("FULL TIME", True, C_DIM)
        self.screen.blit(ft, (WINDOW_W // 2 - ft.get_width() // 2, box_y + 30))

        # Trophy emoji + winner text
        title = self.f_t.render(
            f"{'TEAM 1' if winner == 'team1' else 'TEAM 2'}  WINS!",
            True, col)
        self.screen.blit(title,
            (WINDOW_W // 2 - title.get_width() // 2, box_y + 75))

        # Trophy icon (big)
        trophy = self.f_t.render("*  CHAMPION  *", True, C_GOLD)
        self.screen.blit(trophy,
            (WINDOW_W // 2 - trophy.get_width() // 2, box_y + 135))

        # Instructions
        hint = self.f_m.render(
            "Press  R  to restart    or    Q  to quit",
            True, C_TEXT)
        self.screen.blit(hint,
            (WINDOW_W // 2 - hint.get_width() // 2, box_y + 210))

    def draw_legend(self):
        items = [(C_TEAM1,"Team 1"),(C_GK1,"Team 1 GK"),
                 (C_TEAM2,"Team 2"),(C_GK2,"Team 2 GK"),(C_BALL,"Ball")]
        y0 = FIELD_MARGIN_T + FIELD_H + 12
        x0 = FIELD_MARGIN_L + 10
        for j, (col, txt) in enumerate(items):
            cx = x0 + j*185 + 8
            pygame.draw.circle(self.screen, col, (cx, y0+9), 7)
            self.screen.blit(self.f_s.render(txt, True, C_DIM), (cx+14, y0+2))
    
    def draw_score(self, score):
        y0 = FIELD_MARGIN_T + FIELD_H + 12
        cx = WINDOW_W // 2

        # "SCORE" label
        lbl = self.f_s.render("SCORE", True, C_DIM)
        self.screen.blit(lbl, (cx - lbl.get_width()//2, y0))

        # Team 1 score (gold) — dash — Team 2 score (blue)
        s1   = self.f_b.render(str(score["team1"]), True, C_TEAM1)
        dash = self.f_b.render(" - ",               True, C_TEXT)
        s2   = self.f_b.render(str(score["team2"]), True, C_TEAM2)

        total_w = s1.get_width() + dash.get_width() + s2.get_width()
        x = cx - total_w // 2
        y = y0 + 16
        self.screen.blit(s1,   (x, y));                  x += s1.get_width()
        self.screen.blit(dash, (x, y));                  x += dash.get_width()
        self.screen.blit(s2,   (x, y))


# ══════════════════════════════════════════════════════════════════════════════
#  MAIN
# ══════════════════════════════════════════════════════════════════════════════

def main():
    pygame.init()
    screen = pygame.display.set_mode((WINDOW_W, WINDOW_H))
    pygame.display.set_caption("RoboCup Simulator")
    clock = pygame.time.Clock()

    bridge   = PrologBridge("soccer.pl")
    renderer = Renderer(screen)
    parts    = Particles()

    rnd        = 0
    fps        = DEFAULT_FPS
    paused     = False
    demo       = not bridge.ok
    ball_pulse = 0.0
    goal_team  = None
    goal_alpha = 0.0

    ms_per_rnd = 1000 // fps
    last_step  = pygame.time.get_ticks()

    score = {"team1": 0, "team2": 0}
    just_scored = False   # guard to prevent double-counting
    game_over = False          # <-- เพิ่ม
    winner    = None           # <-- เพิ่ม
    WIN_SCORE = 2

    notifs = Notifications()

    # Announce kickoff
    if bridge.starter:
        tnum = "1" if bridge.starter == "team1" else "2"
        col  = C_TEAM1 if bridge.starter == "team1" else C_TEAM2
        notifs.push(f"KICKOFF  -  Team {tnum} starts", col)
        print(f"[KICKOFF] {bridge.starter} starts")
     
    while True:
        clock.tick(60)

        for ev in pygame.event.get():
            if ev.type == pygame.QUIT:
                pygame.quit(); sys.exit()
            if ev.type == pygame.KEYDOWN:
                if ev.key in (pygame.K_q, pygame.K_ESCAPE):
                    pygame.quit(); sys.exit()
                elif ev.key == pygame.K_SPACE:
                    paused = not paused
                elif ev.key == pygame.K_UP:
                    fps = min(MAX_FPS, fps+1); ms_per_rnd = 1000//fps
                elif ev.key == pygame.K_DOWN:
                    fps = max(MIN_FPS, fps-1); ms_per_rnd = 1000//fps
                elif ev.key == pygame.K_r:
                    print("[INFO] Restarting simulator...")
                    pygame.quit()  
                    os.execv(sys.executable, ['python'] + sys.argv) 

        now = pygame.time.get_ticks()
        if not paused and not game_over and (now - last_step) >= ms_per_rnd:
            last_step = now
            old_b = bridge.ball()
            bridge.step()
            rnd  += 1
            new_b = bridge.ball()

            movement = abs(new_b[0]-old_b[0]) + abs(new_b[1]-old_b[1])

            if movement >= 3:
                ball_pulse = 1.0
                sx, sy = to_screen(*new_b)
                parts.burst(sx, sy, (255, 255, 180), 18)

            # --- kick notification (only on meaningful movement) ---
            if movement >= 5:
                kicker = nearest_player(old_b[0], old_b[1], bridge.players())
                if kicker:
                    tnum = "1" if kicker["team"] == "team1" else "2"
                    short = {"goalkeeper":"GK","defender1":"D1","defender2":"D2", "forward1":"F1","forward2":"F2"}.get(kicker["role"], "?")
                    col = C_TEAM1 if kicker["team"] == "team1" else C_TEAM2
                    notifs.push(f"KICK  -  Team {tnum} {short}", col)

            bx, by = new_b
            scored = None
            if bx >= 98 and 30 <= by <= 40:   scored = "team1"
            elif bx <= 2 and 30 <= by <= 40:  scored = "team2"

            if scored and not just_scored:
                score[scored] += 1
                goal_team  = scored
                goal_alpha = 1.0
                col = C_TEAM1 if scored == "team1" else C_TEAM2
                parts.burst(*to_screen(*new_b), col, 100)
                just_scored = True
                tnum = "1" if scored == "team1" else "2"
                notifs.push(f"GOAL!  Team {tnum} scores  -  ball reset", col)
                print(f"[GOAL] {scored}  |  Score: "
                    f"Team1 {score['team1']} - {score['team2']} Team2")

                if score[scored] >= WIN_SCORE:
                    game_over = True
                    winner = scored
                    # confetti ใหญ่ฉลอง
                    for _ in range(3):
                        parts.burst(WINDOW_W // 2, WINDOW_H // 2,
                                    C_TEAM1 if winner == "team1" else C_TEAM2, 80)
                        parts.burst(WINDOW_W // 2, WINDOW_H // 2, C_GOLD, 60)
                    print(f"[GAME OVER] {winner} wins "
                          f"{score['team1']}-{score['team2']}!")

            elif not scored:
                just_scored = False

        ball_pulse = max(0.0, ball_pulse - 0.04)
        goal_alpha = max(0.0, goal_alpha - 0.008)

        renderer.draw_field()
        renderer.draw_gk_zones()
        parts.tick(screen)

        for p in bridge.players():
            renderer.draw_player(p)

        renderer.draw_ball(*bridge.ball(), ball_pulse)
        renderer.draw_hud(rnd, fps, bridge.roles(), bridge.subs(), paused, demo, bridge.bench())
        renderer.draw_goal_banner(goal_team, goal_alpha)
        renderer.draw_legend()
        renderer.draw_score(score)
        notifs.draw(screen, renderer.f_s)

        if game_over:
            renderer.draw_winner_banner(winner)

        pygame.display.flip()


if __name__ == "__main__":
    main()
