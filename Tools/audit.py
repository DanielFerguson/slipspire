"""Independent check of Slipspire minimum glides using reverse graph distances.

Only for offline content review. No dependency on the game engine or Swift.
"""
from collections import defaultdict, deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "App" / "Courses"


class Board:
    def __init__(self, source):
        header, layout = source.strip().split("\n---\n")
        self.info = dict(line.split(": ", 1) for line in header.splitlines())
        self.w = len(layout.splitlines()[0])
        self.steps = dict(zip("URDL", (-self.w, 1, self.w, -1)))
        self.grid = layout.replace("\n", "")
        self.goal = self.grid.index("G")

        def records(key):
            return self.info.get(key, "").replace(";", "").split()

        def index(coords):
            x, y = coords.split(",")
            return int(y) * self.w + int(x)

        def vectors(key):
            for value in records(key):
                xy, d = value.rsplit(",", 1)
                yield index(xy), self.steps[d]

        def groups(key):
            return {index(xy): group for group, xy in
                    (item.split("@") for item in records(key))}

        self.ridges = set(vectors("ridges"))
        self.wind = dict(vectors("currents"))
        self.pressure = groups("pressure_switches")
        self.toggle = groups("toggle_switches")
        self.gate = groups("gates")
        self.runes = groups("runes")
        self.requires = set(self.info.get("goal_requires", "").replace(",", "").split())
        blocks = frozenset(index(s) for s in records("blocks"))
        self.start = (self.grid.index("S"), blocks, frozenset(), frozenset(), frozenset())

    def won(self, state):
        return state[0] == self.goal and self.requires <= state[-1]

    def move(self, state, direction, events=None):
        start, blocks, cracks, latches, runes = state
        held = self.pressure.get(start)
        p, step = start, self.steps[direction]
        pending, seen = set(), set()

        def solid(cell):
            return (self.grid[cell] in "#O" or cell in blocks or
                    (cell in self.gate and self.gate[cell] != held and self.gate[cell] not in latches))

        while (p, step) not in self.ridges:
            key = (p, step, latches, runes)
            if key in seen:
                return None
            seen.add(key)
            q = p + step
            if q in blocks:
                b = q
                while (b, step) not in self.ridges and b + step != self.goal and not solid(b + step):
                    b += step
                if b != q:
                    blocks = blocks - {q} | {b}
                    p = q
                break
            if solid(q):
                break
            p = q
            if p in cracks:
                return None
            if self.grid[p] == "F":
                pending.add(p)
            if p in self.toggle:
                latches = latches ^ {self.toggle[p]}
            if p in self.runes:
                runes = runes | {self.runes[p]}
            if events is not None:
                events.append(p)
            if self.grid[p] == "P" or (p == self.goal and self.requires <= runes):
                break
            step = self.wind.get(p, step)
        if p == start and len(seen) <= 1:
            return None
        return p, blocks, cracks | pending, latches, runes

    def choices(self, route):
        # A move offers a choice when at least two distinct successors
        # have not already appeared on this witness route.
        node = self.start
        seen = set()
        count = 0
        for step in route:
            seen.add(node)
            if len(set(self.graph[node].values()) - seen) >= 2:
                count += 1
            node = self.graph[node][step]
        return count

    def analyze(self):
        graph, back = {}, defaultdict(list)
        pending = [self.start]
        ends = []
        while pending:
            state = pending.pop()
            if state in graph:
                continue
            if len(graph) > 50000:
                raise ValueError("Board exceeded analysis budget")
            graph[state] = {}
            if self.won(state):
                ends.append(state)
                continue
            for d in self.steps:
                new = self.move(state, d)
                if new and new != state:
                    graph[state][d] = new
                    back[new].append(state)
                    pending.append(new)

        # Count *all* shortest action sequences, including convergent paths.
        queue = deque(ends)
        distance = {end: 0 for end in ends}
        count = {end: 1 for end in ends}
        while queue:
            child = queue.popleft()
            for parent in back[child]:
                if parent not in distance:
                    distance[parent] = distance[child] + 1
                    count[parent] = 0
                    queue.append(parent)
                if distance[parent] == distance[child] + 1:
                    count[parent] += count[child]

        self.graph, self.distance, self.count = graph, distance, count
        self.traps = len(graph) - len(distance)
        if self.start not in distance:
            return None
        route = ""
        node = self.start
        while distance[node]:
            step = next(k for k, n in graph[node].items() if distance.get(n) == distance[node] - 1)
            node = graph[node][step]
            route += step
        return route


def audit():
    boards = {}
    for path in ROOT.rglob("*.ice"):
        board = Board(path.read_text())
        key = board.info["id"]
        if key in boards:
            raise ValueError(f"Repeated course id {key}")
        boards[key] = board
    total = moves = states = traps = 0
    print(f"{'Course':25} {'Min':>3} {'Ways':>4} {'States':>6} {'Traps':>5} {'Choices':>7}   Route")
    for pack in ("foundation", "powder", "ridges", "currents", "shifting", "fracture", "mechanisms", "summit"):
        ids = (ROOT / (pack + ".icepack")).read_text().split("\n---\n")[1].split()
        for key in ids:
            course = boards.pop(key)
            route = course.analyze()
            info = course.info
            ways = course.count.get(course.start, 0)
            if (not route or len(route) != int(info["expect_moves"]) or
                    ways != int(info["expect_optimal_routes"]) or
                    course.traps > int(info["expect_max_traps"])):
                raise ValueError(f"{key}: route={route}, optimal routes={ways}, traps={course.traps}")
            print(f"{info['name']:25} {len(route):3} {ways:4} {len(course.graph):6} {course.traps:5} {course.choices(route):7}   {route}")
            total += 1
            moves += len(route)
            states += len(course.graph)
            traps += course.traps
    if boards:
        raise ValueError(f"Unlisted courses {list(boards)}")
    print(f"{total} courses, {moves} glides, {states} reachable states, {traps} traps")


if __name__ == "__main__":
    audit()
