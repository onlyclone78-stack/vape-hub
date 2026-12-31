import math

RACES = ("Human", "Mink", "Fishman", "Skypiea", "Ghoul", "Cyborg", "Draco")
ALIASES = {name.lower(): name for name in RACES} | {"rabbit": "Mink", "shark": "Fishman", "angel": "Skypiea"}


def race(value):
    return ALIASES.get(str(value).strip().lower())


def text(value, limit=200):
    return str(value or "").strip()[:limit]


def number(value, maximum=10**15):
    if isinstance(value, bool) or value is None:
        return None
    if not isinstance(value, (int, float)) or not math.isfinite(value) or value < 0:
        raise ValueError("Invalid numeric stat")
    return min(value, maximum)


def normalize(payload):
    if not isinstance(payload, dict):
        raise ValueError("Expected an account object")
    identity = payload.get("account")
    if not isinstance(identity, dict):
        raise ValueError("Missing account")
    user_id = number(identity.get("userId"), 10**13)
    if not user_id or int(user_id) != user_id:
        raise ValueError("Invalid userId")
    username = text(identity.get("username"), 32)
    if not username or not all(char.isascii() and (char.isalnum() or char == "_") for char in username):
        raise ValueError("Invalid Roblox username")
    configured = payload.get("configuredRaces", [])
    if not isinstance(configured, list):
        raise ValueError("configuredRaces must be an array")
    configured = list(dict.fromkeys(filter(None, (race(item) for item in configured))))[:7]
    raw_races = payload.get("races", {})
    if not isinstance(raw_races, dict):
        raise ValueError("races must be an object")
    normalized_races = {}
    for name in RACES:
        entry = raw_races.get(name, {})
        if not isinstance(entry, dict):
            raise ValueError("Invalid race entry")
        level = entry.get("level")
        if isinstance(level, bool) or (level is not None and level not in (1, 2, 3, 4)):
            raise ValueError("Invalid race level")
        verified = entry.get("verified") is True
        normalized_races[name] = {"level": max(3, level or 3) if verified else min(level, 2) if level else None, "verified": verified}
    stats = payload.get("stats", {})
    if not isinstance(stats, dict):
        raise ValueError("Invalid stats")
    allowed_stats = ("beli", "fragments", "level", "bounty", "honor", "health", "maxHealth", "energy", "maxEnergy", "ping", "exp")
    stats = {key: number(stats.get(key)) for key in allowed_stats}
    stats["fruit"] = text(payload.get("stats", {}).get("fruit"), 60)
    build = payload.get("stats", {}).get("build", {})
    stats["build"] = {key: number(build.get(key)) for key in ("melee", "defense", "sword", "gun", "fruit")} if isinstance(build, dict) else {}
    session = payload.get("session", {})
    if not isinstance(session, dict):
        raise ValueError("Invalid session")
    seq = number(session.get("sequence"), 10**12)
    if seq is None or int(seq) != seq:
        raise ValueError("Missing sequence")
    run_id = text(session.get("runId"), 80)
    if not run_id:
        raise ValueError("Missing runId")
    current_race = race(payload.get("currentRace"))
    locked_race = race(payload.get("activeRace"))
    stage = text(payload.get("state"), 20)
    if stage not in ("running", "completed", "stopped", "waiting"):
        stage = "running"
    sea = payload.get("sea")
    if sea not in (1, 2, 3):
        sea = None
    flowers = payload.get("flowers", {})
    flowers = {str(index): flowers.get(str(index)) is True for index in (1, 2, 3)} if isinstance(flowers, dict) else {}
    runtime = payload.get('runtime', {})
    if isinstance(runtime,list) and not runtime:runtime={}
    if not isinstance(runtime,dict):raise ValueError('Invalid runtime')
    runtime=dict(runtime)
    for section in ('cyborg','ghoul','hop','webhook'):
        if isinstance(runtime.get(section),list) and not runtime[section]:runtime[section]={}
        if runtime.get(section) is not None and not isinstance(runtime.get(section),dict):raise ValueError('Invalid runtime section: '+section)
    raw_runtime=runtime
    runtime = {
        'version':text(runtime.get('version'),20),
        'heartbeatSeconds':number(runtime.get('heartbeatSeconds'),120),
        'cyborg':{k:text((runtime.get('cyborg') or {}).get(k),80) for k in ('state','reply')},
        'ghoul':{k:text((runtime.get('ghoul') or {}).get(k),80) for k in ('stage','target')},
        'hop':{k:text((runtime.get('hop') or {}).get(k),80) for k in ('kind','state')},
        'webhook':{k:text((runtime.get('webhook') or {}).get(k),240) for k in ('status','race','error')},
    }
    for section,keys in {'cyborg':('chests',),'ghoul':('health','ectoplasm','attempts'),'hop':('httpStatus','attempts','age','players'),'webhook':('httpStatus','pending')}.items():
        raw=raw_runtime.get(section) or {}
        if not isinstance(raw,dict):raise ValueError('Invalid runtime section')
        runtime[section].update({k:number(raw.get(k)) for k in keys})
    completed = sum(normalized_races[name]["verified"] for name in configured)
    acquired = payload.get('acquiredRaces', {})
    if not isinstance(acquired, dict):
        raise ValueError('Invalid acquiredRaces')
    acquired = {name: acquired.get(name) is True for name in ('Cyborg', 'Ghoul')}
    control = payload.get('control', {})
    if not isinstance(control, dict):raise ValueError('Invalid control acknowledgment')
    revision = number(control.get('revision'),10**15) or 0
    if int(revision)!=revision:raise ValueError('Invalid config revision')
    control = {'supported':control.get('supported') is True,'revision':int(revision),'source':text(control.get('source'),20),'paused':control.get('paused') is True}
    return {
        "account": {"userId": int(user_id), "username": username, "displayName": text(identity.get("displayName") or username, 60)},
        "configuredRaces": configured, "races": normalized_races,
        "acquiredRaces": acquired,
        "control": control,
        "runtime": runtime,
        "progress": {"completed": completed, "required": len(configured), "remaining": len(configured) - completed, "allVerified": sum(entry["verified"] for entry in normalized_races.values())},
        "stats": stats, "currentRace": current_race, "activeRace": locked_race,
        "state": "stopped" if stage == "stopped" else "completed" if configured and completed == len(configured) else stage if stage != "completed" else "running",
        "phase": text(payload.get("phase"), 80), "status": text(payload.get("status"), 240),
        "sea": sea, "jobId": text(payload.get("jobId"), 80), "placeId": number(payload.get("placeId")),
        "session": {"runId": run_id, "sequence": int(seq), "elapsed": number(session.get("elapsed")) or 0},
        "flowers": flowers, "errors": number(payload.get("errors")) or 0,
        "targetBeli": number(payload.get("targetBeli")) or 0,
        "targetFragments": number(payload.get("targetFragments")) or 0,
    }


