"""NEXUS 3D obby prototype — Panda3D."""
import math
import sys
from direct.showbase.ShowBase import ShowBase
from direct.gui.OnscreenText import OnscreenText
from direct.task import Task
from panda3d.core import (
    AmbientLight, DirectionalLight, Vec3, Vec4,
    WindowProperties, TextNode
)
from profiles import create_or_load_profile


class NexusGame(ShowBase):
    def __init__(self):
        super().__init__()
        self.disableMouse()
        self.setBackgroundColor(0.035, 0.055, 0.11, 1)
        # A default local profile keeps both windowed builds and source runs non-blocking.
        self.nickname = create_or_load_profile("Player")
        self.keys = {key: False for key in ("w", "a", "s", "d")}
        self.accept("w", self.set_key, ["w", True])
        self.accept("w-up", self.set_key, ["w", False])
        self.accept("a", self.set_key, ["a", True])
        self.accept("a-up", self.set_key, ["a", False])
        self.accept("s", self.set_key, ["s", True])
        self.accept("s-up", self.set_key, ["s", False])
        self.accept("d", self.set_key, ["d", True])
        self.accept("d-up", self.set_key, ["d", False])
        self.accept("space", self.jump)
        self.accept("escape", sys.exit)

        self.add_lighting()
        self.platforms = []
        self.checkpoint = Vec3(0, 0, 0.55)
        self.build_level()
        self.player = self.loader.loadModel("models/misc/sphere")
        self.player.reparentTo(self.render)
        self.player.setScale(0.48, 0.48, 0.72)
        self.player.setColor(0.25, 0.88, 1.0, 1)
        self.player.setPos(self.checkpoint.x, self.checkpoint.y, 1.0)
        self.velocity_z = 0.0
        self.on_ground = False
        self.camera_heading = 0
        self.hud = OnscreenText(
            text=f"NEXUS  /  {self.nickname}\nWASD move   SPACE jump   ESC quit",
            pos=(-1.30, 0.91), align=TextNode.ALeft, scale=0.045,
            fg=(0.82, 0.93, 1, 1), mayChange=True
        )
        self.status = OnscreenText(
            text="REACH THE PORTAL  →", pos=(0, 0.88), align=TextNode.ACenter,
            scale=0.055, fg=(0.35, 1, 0.78, 1), mayChange=True
        )
        self.taskMgr.add(self.update, "nexus-update")
        props = WindowProperties()
        props.setTitle("NEXUS — AI Models Progress Experiment")
        self.win.requestProperties(props)

    def set_key(self, key, value):
        self.keys[key] = value

    def add_lighting(self):
        ambient = AmbientLight("ambient")
        ambient.setColor(Vec4(0.48, 0.52, 0.68, 1))
        self.render.setLight(self.render.attachNewNode(ambient))
        sun = DirectionalLight("sun")
        sun.setColor(Vec4(0.9, 0.94, 1, 1))
        sun_np = self.render.attachNewNode(sun)
        sun_np.setHpr(-35, -55, 0)
        self.render.setLight(sun_np)

    def cube(self, name, pos, scale, color):
        node = self.loader.loadModel("models/box")
        node.reparentTo(self.render)
        node.setName(name)
        node.setPos(*pos)
        node.setScale(*scale)
        node.setColor(*color)
        node.setShaderAuto()
        return node

    def add_platform(self, name, pos, scale, color, kind="static", amplitude=0):
        node = self.cube(name, pos, scale, color)
        self.platforms.append({
            "node": node, "kind": kind, "base": Vec3(*pos),
            "scale": Vec3(*scale), "amplitude": amplitude,
            "phase": len(self.platforms) * 0.9, "hidden_until": 0
        })

    def build_level(self):
        self.add_platform("start-island", (0, 0, -0.35), (5, 5, 0.35), (0.12, 0.2, 0.36, 1))
        self.add_platform("checkpoint-1", (0, 5, 0), (1.7, 1.5, 0.25), (0.1, 0.85, 0.72, 1))
        self.add_platform("moving-1", (2.5, 8, 0.3), (1.5, 1.5, 0.25), (0.25, 0.65, 1, 1), "moving", 1.7)
        self.add_platform("vanish-1", (0, 11, 0.6), (1.5, 1.5, 0.25), (1, 0.45, 0.35, 1), "vanish")
        self.add_platform("moving-2", (-2.4, 14, 0.9), (1.5, 1.5, 0.25), (0.7, 0.4, 1, 1), "moving", 1.8)
        self.add_platform("checkpoint-2", (0, 17, 1.1), (1.8, 1.8, 0.3), (0.1, 0.95, 0.65, 1))
        self.cube("portal-frame", (0, 21, 2.2), (1.5, 0.25, 2.2), (0.1, 0.95, 0.7, 1))
        self.cube("portal-glow", (0, 21, 2.2), (1.05, 0.12, 1.65), (0.2, 0.45, 1, 1))

        # Decorative floating geometry gives the scene depth.
        for i in range(14):
            x = math.sin(i * 1.7) * 8
            y = (i * 2.8) % 27
            z = 2 + (i % 4) * 1.2
            star = self.cube(f"floating-{i}", (x, y, z), (0.12, 0.12, 0.12),
                             (0.25, 0.55, 1, 1))
            star.setHpr(i * 19, i * 13, i * 7)

    def jump(self):
        if self.on_ground:
            self.velocity_z = 8.5
            self.on_ground = False

    def update(self, task):
        dt = min(globalClock.getDt(), 0.04)
        now = task.time
        p = self.player.getPos()

        move = Vec3(0, 0, 0)
        heading = math.radians(self.camera_heading)
        forward = Vec3(-math.sin(heading), math.cos(heading), 0)
        right = Vec3(math.cos(heading), math.sin(heading), 0)
        if self.keys["w"]: move += forward
        if self.keys["s"]: move -= forward
        if self.keys["d"]: move += right
        if self.keys["a"]: move -= right
        if move.lengthSquared() > 0:
            move.normalize()
            p += move * 6.5 * dt

        old_z = p.z
        self.velocity_z -= 20 * dt
        p.z += self.velocity_z * dt
        self.on_ground = False

        # Platform top checks are deliberately simple for this first prototype.
        for item in self.platforms:
            node = item["node"]
            if item["kind"] == "vanish" and now < item["hidden_until"]:
                continue
            center = node.getPos()
            half = item["scale"] * 0.5
            top = center.z + half.z
            if (abs(p.x - center.x) <= half.x + 0.32 and
                abs(p.y - center.y) <= half.y + 0.32 and
                old_z >= top - 0.12 and p.z <= top and self.velocity_z <= 0):
                p.z = top + 0.72
                self.velocity_z = 0
                self.on_ground = True
                if item["kind"] == "vanish":
                    item["hidden_until"] = now + 2.2
                    node.hide()
                if "checkpoint" in node.getName():
                    self.checkpoint = Vec3(center.x, center.y, top + 0.72)

        for item in self.platforms:
            node = item["node"]
            if item["kind"] == "moving":
                node.setX(item["base"].x + math.sin(now * 1.5 + item["phase"]) * item["amplitude"])
            elif item["kind"] == "vanish" and now >= item["hidden_until"]:
                node.show()

        if p.z < -8:
            p = Vec3(self.checkpoint.x, self.checkpoint.y, self.checkpoint.z + 0.1)
            self.velocity_z = 0
            self.status.setText("CHECKPOINT RESTORED")
        if p.y >= 19.8:
            self.status.setText("LEVEL COMPLETE!  —  NEXUS PROTOTYPE")
        self.player.setPos(p)

        self.camera_heading = 0
        self.camera.setPos(p.x, p.y - 10, p.z + 5.5)
        self.camera.lookAt(p.x, p.y + 1.5, p.z + 0.8)
        return Task.cont


if __name__ == "__main__":
    NexusGame().run()
