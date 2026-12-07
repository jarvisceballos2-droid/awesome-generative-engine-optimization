"""Checks the Kitchen Brain cookbook before it ships.

Usage: python3 tools/validate_recipes.py KitchenBrain/RecipeLibrary.json [more files or folders]
Each file is a JSON array of recipes. Prints every error (fix them all) and a summary of the mix:
familiar / new / adventurous, gourmet, styles, meals and cuisines. It also catches missing allergy
flags (soy sauce without "soy", butter without "dairy") and "vegetarian" dishes with meat or fish sauce.
"""
import json, re, sys, os, collections

MEALS = {"breakfast", "lunch", "dinner", "snack"}
LEVELS = {"familiar", "new", "adventurous"}
STYLES = {"meat", "fish", "dairy", "vegetarian", "vegan", "pareve"}
DIFF = {"easy", "medium", "hard"}
CATS = {"produce", "bakery", "dairy", "meat", "seafood", "frozen", "pantry", "spices", "snacks", "beverages", "other"}
FLAGS = {"pork", "shellfish", "alcohol", "nuts", "peanuts", "gluten", "dairy", "egg", "soy", "sesame", "fish"}
STAPLE_KEYWORDS = {"salt", "black pepper", "oil", "olive oil", "water"}
KEYS = {"title", "cuisine", "meals", "level", "gourmet", "bridge", "summary", "minutes", "difficulty", "style",
        "serves", "costPerServing", "contains", "ingredients", "steps", "tip", "swap"}

# word -> flag it needs (checked against ingredient names, lowercase, whole-word-ish)
NEEDS = [
    (r"\b(bacon|pancetta|guanciale|prosciutto|ham|pork|chorizo|lard|sausage|salami|pepperoni|lap cheong|char siu|mortadella|speck|nduja|'nduja|chicharr[oó]n)\b", "pork"),
    (r"\b(shrimp|prawns?|crab|lobster|clams?|mussels?|oysters?|scallops?|crawfish|crayfish|langoustines?|squid|calamari|octopus|shellfish)\b", "shellfish"),
    (r"\b(wine|beer|sake|mirin|rum|brandy|cognac|sherry|vodka|whiskey|whisky|bourbon|tequila|marsala|vermouth|shaoxing|cider|stout|ale|lager|liqueur|calvados|port|madeira|soju|grappa|kirsch|pastis|ouzo|arak)\b", "alcohol"),
    (r"\b(peanuts?|peanut butter|peanut oil)\b", "peanuts"),
    (r"\b(almonds?|cashews?|walnuts?|pecans?|pistachios?|hazelnuts?|pine nuts|macadamias?|brazil nuts|almond flour|almond milk|marzipan|praline|nutella)\b", "nuts"),
    (r"\b(butter|milk|cream|cheese|yogurt|yoghurt|ghee|parmesan|mozzarella|ricotta|feta|cheddar|paneer|labneh|kefir|buttermilk|cr[eè]me fra[iî]che|mascarpone|queso|cotija|gruy[eè]re|pecorino|halloumi|burrata|sour cream|custard|condensed milk|evaporated milk|ice cream|whey)\b", "dairy"),
    (r"\b(eggs?|egg yolks?|egg whites?|mayonnaise|mayo|aioli)\b", "egg"),
    (r"\b(soy sauce|tamari|tofu|miso|edamame|soybeans?|tempeh|doenjang|gochujang|hoisin|doubanjiang|fermented black beans|douchi|natto|shoyu|kecap manis|yuba)\b", "soy"),
    (r"\b(sesame|tahini|gomasio|za'atar)\b", "sesame"),
    (r"\b(fish sauce|anchov(y|ies)|salmon|tuna|cod|halibut|tilapia|trout|sardines?|mackerel|snapper|bass|haddock|catfish|swordfish|bonito|dashi|katsuobushi|fish|bacalao|salt cod|branzino|sea bream|pollock|herring|worcestershire|shrimp paste|belacan|bagoong)\b", "fish"),
    (r"\b(flour|bread|breadcrumbs|panko|pasta|spaghetti|noodles?|couscous|bulgur|farro|barley|semolina|tortillas?|pita|naan|soy sauce|wheat|seitan|udon|ramen|orzo|crackers|croutons|dumpling wrappers|wonton wrappers|phyllo|filo|puff pastry|pie crust|biscuits?|brioche|baguette|rolls?|buns?|hoisin|beer|malt|lasagna|gnocchi|ziti|penne|rigatoni|fusilli|linguine|fettuccine|tagliatelle|pappardelle|macaroni|freekeh|rye|spelt|matzo|graham)\b", "gluten"),
]
MEATY = r"\b(chicken|beef|pork|lamb|veal|turkey|duck|goat|bacon|ham|sausage|chorizo|pancetta|prosciutto|guanciale|steak|brisket|oxtail|venison|rabbit|lard|gelatin|chicken (stock|broth)|beef (stock|broth)|bone broth|salami|mince|ground meat|short ribs|liver|tripe|bison|quail|goose|mutton|suet|schmaltz)\b"
FISHY = r"\b(fish sauce|anchov(y|ies)|oyster sauce|shrimp|prawns?|crab|lobster|clams?|mussels?|oysters?|scallops?|salmon|tuna|cod|halibut|trout|sardines?|mackerel|snapper|bass|dashi|bonito|katsuobushi|squid|octopus|worcestershire|shrimp paste|belacan|bagoong|fish)\b"
ANIMAL_NOT_VEGAN = r"\b(honey|eggs?|butter|milk|cream|cheese|yogurt|ghee|gelatin|mayonnaise|mayo)\b"

def err(errors, where, msg):
    errors.append(f"{where}: {msg}")

def check_recipe(r, where, errors):
    if not isinstance(r, dict):
        err(errors, where, "not an object"); return
    missing = KEYS - r.keys()
    extra = r.keys() - KEYS
    if missing: err(errors, where, f"missing keys {sorted(missing)}")
    if extra: err(errors, where, f"unknown keys {sorted(extra)}")
    t = r.get("title", "")
    if not isinstance(t, str) or not (3 <= len(t) <= 48): err(errors, where, f"title must be 3-48 chars: {t!r}")
    if isinstance(t, str) and t and t[0].islower(): err(errors, where, "title should start with a capital letter")
    if not isinstance(r.get("cuisine"), str) or not r.get("cuisine"): err(errors, where, "cuisine must be a non-empty string")
    meals = r.get("meals")
    if not isinstance(meals, list) or not meals or not set(meals) <= MEALS: err(errors, where, f"meals must be a non-empty subset of {sorted(MEALS)}")
    if r.get("level") not in LEVELS: err(errors, where, f"level must be one of {sorted(LEVELS)}")
    if not isinstance(r.get("gourmet"), bool): err(errors, where, "gourmet must be true/false")
    bridge = r.get("bridge", "")
    if not isinstance(bridge, str) or len(bridge) > 80: err(errors, where, "bridge must be a string of at most 80 chars")
    if r.get("level") in ("new", "adventurous") and not bridge: err(errors, where, "new/adventurous dishes need a bridge line")
    s = r.get("summary", "")
    if not isinstance(s, str) or not (40 <= len(s) <= 180): err(errors, where, f"summary must be 40-180 chars (is {len(s) if isinstance(s, str) else '?'})")
    m = r.get("minutes")
    if not isinstance(m, int) or not (2 <= m <= 600): err(errors, where, "minutes must be an int 2-600")
    if r.get("difficulty") not in DIFF: err(errors, where, f"difficulty must be one of {sorted(DIFF)}")
    style = r.get("style")
    if style not in STYLES: err(errors, where, f"style must be one of {sorted(STYLES)}")
    if not isinstance(r.get("serves"), int) or not (1 <= r.get("serves", 0) <= 12): err(errors, where, "serves must be an int 1-12")
    c = r.get("costPerServing")
    if not isinstance(c, (int, float)) or not (0.3 <= c <= 40): err(errors, where, "costPerServing must be a number 0.3-40")
    flags = r.get("contains")
    if not isinstance(flags, list) or not set(flags) <= FLAGS: err(errors, where, f"contains must be a subset of {sorted(FLAGS)}"); flags = []
    ings = r.get("ingredients")
    if not isinstance(ings, list) or not (3 <= len(ings) <= 22): err(errors, where, "ingredients must be a list of 3-22"); ings = []
    names = []
    for i, ing in enumerate(ings):
        w = f"{where} ingredient {i+1}"
        if not isinstance(ing, dict): err(errors, w, "not an object"); continue
        allowed = {"name", "amount", "keyword", "category", "staple"}
        if not {"name", "amount", "keyword", "category"} <= ing.keys() or not ing.keys() <= allowed:
            err(errors, w, f"keys must be name, amount, keyword, category (+ optional staple); got {sorted(ing.keys())}"); continue
        n, a, k, cat = ing["name"], ing["amount"], ing["keyword"], ing["category"]
        if not all(isinstance(x, str) and x for x in (n, a, k)): err(errors, w, "name, amount, keyword must be non-empty strings"); continue
        if k != k.lower(): err(errors, w, f"keyword must be lowercase: {k!r}")
        if k.lower() not in n.lower(): err(errors, w, f"keyword {k!r} must appear in the name {n!r}")
        if cat not in CATS: err(errors, w, f"category {cat!r} not in {sorted(CATS)}")
        if ing.get("staple"):
            if k not in STAPLE_KEYWORDS: err(errors, w, f"staple only for keywords {sorted(STAPLE_KEYWORDS)}")
        names.append(n.lower())
    joined = " | ".join(names)
    for pattern, flag in NEEDS:
        hit = re.search(pattern, joined)
        if hit and flag not in flags:
            # common false friends
            word = hit.group(0)
            if flag == "dairy" and re.search(r"\b(coconut|almond|oat|soy|cashew|peanut|nut|apple|cocoa) (milk|cream|butter|yogurt)\b|\bpeanut butter\b|\bcocoa butter\b|\bcream of tartar\b|\bbutter beans?\b|\bbutternut\b|\bbutter lettuce\b|\bcream crackers\b|\bvegan (butter|cheese|cream)\b|\bplant-based\b|\bdairy-free\b", joined):
                rest = re.sub(r"\b(coconut|almond|oat|soy|cashew|peanut|nut|apple|cocoa) (milk|cream|butter|yogurt)\b|\bpeanut butter\b|\bcocoa butter\b|\bcream of tartar\b|\bbutter beans?\b|\bbutternut\b|\bbutter lettuce\b|\bvegan (butter|cheese|cream)\b", "", joined)
                if not re.search(pattern, rest):
                    continue
            if flag == "gluten" and re.search(r"\b(rice|corn|gluten-free|chickpea|cassava|tapioca|buckwheat|potato|coconut|almond|glass|cellophane|mung bean|sweet potato|soba) (noodles?|flour|tortillas?|paper|wrappers?|pasta|bread)\b|\brice noodles?\b|\bcorn tortillas?\b|\bmasa\b", joined):
                rest = re.sub(r"\b(rice|corn|gluten-free|chickpea|cassava|tapioca|buckwheat|potato|coconut|almond|glass|cellophane|mung bean|sweet potato) (noodles?|flour|tortillas?|paper|wrappers?|pasta|bread)\b|\brice noodles?\b|\bcorn tortillas?\b|\bmasa( harina)?\b", "", joined)
                if not re.search(pattern, rest):
                    continue
            if flag == "nuts" and word in ("praline",):
                pass
            if flag == "fish" and re.search(r"\bfish\b", word) and "fish sauce" not in joined and not re.search(pattern.replace(r"|fish)", ")"), joined):
                # bare 'fish' in a name like 'fish fillets' still needs the flag
                pass
            if flag == "alcohol" and word in ("port",) :
                continue
            if flag == "alcohol":
                # Vinegars made from wine, sherry or cider contain no alcohol.
                rest = re.sub(r"\b(red |white |rice |rice wine |sherry |cider |apple cider |champagne |malt |wine )?(wine |sherry |cider )?vinegar\b", "", joined)
                if not re.search(pattern, rest):
                    continue
            if flag == "gluten" and word in ("rolls", "roll", "buns", "bun") and "bread" not in joined:
                pass
            err(errors, where, f"ingredient {word!r} needs '{flag}' in contains")
    if style in ("vegetarian", "vegan", "pareve", "dairy") and re.search(MEATY, joined) and not re.search(r"\b(vegetable|mushroom|veggie) (stock|broth)\b", joined.replace(re.search(MEATY, joined).group(0), "", 1) if False else ""):
        meat_hit = re.search(MEATY, joined).group(0)
        if not re.search(r"\b(vegan|plant-based|vegetarian|meatless|soy) " + re.escape(meat_hit), joined):
            err(errors, where, f"style {style} but has {meat_hit!r}")
    if style in ("vegetarian", "vegan", "pareve", "dairy"):
        fh = re.search(FISHY, joined)
        if fh and not re.search(r"\b(vegan|vegetarian|mushroom|plant-based) (fish sauce|oyster sauce|worcestershire)\b", joined):
            err(errors, where, f"style {style} but has {fh.group(0)!r} (use a vegetarian version and say so in the name, or change style)")
    if style == "vegan":
        ah = re.search(ANIMAL_NOT_VEGAN, joined)
        if ah:
            word = ah.group(0)
            if not re.search(r"\b(vegan|plant-based|coconut|almond|oat|soy|cashew|peanut|nut|cocoa|apple|dairy-free) " + re.escape(word), joined) and not re.search(r"\b" + re.escape(word) + r"\b (substitute|replacer)", joined):
                if not (word in ("butter",) and re.search(r"\b(peanut|almond|cashew|cocoa|nut|vegan) butter\b|\bbutter beans?\b|\bbutternut\b|\bbutter lettuce\b", joined) and not re.search(r"(?<!peanut )(?<!almond )(?<!cashew )(?<!cocoa )(?<!nut )(?<!vegan )\bbutter\b(?! beans?)(?!nut)(?! lettuce)", joined)):
                    err(errors, where, f"style vegan but has {word!r}")
    cats = {i.get("category") for i in ings if isinstance(i, dict)}
    if "meat" in cats and style != "meat": err(errors, where, "has a meat-category ingredient, so style must be meat")
    if "seafood" in cats and style not in ("fish", "meat"): err(errors, where, "has seafood, so style must be fish (or meat if it also has meat)")
    if style == "dairy" and "dairy" not in flags: err(errors, where, "style dairy needs 'dairy' in contains")
    steps = r.get("steps")
    if not isinstance(steps, list) or not (3 <= len(steps) <= 12) or not all(isinstance(x, str) and 15 <= len(x) <= 420 for x in steps):
        err(errors, where, "steps must be 3-12 strings of 15-420 chars")
    if not isinstance(r.get("tip"), str) or len(r.get("tip", "")) > 240: err(errors, where, "tip must be a string up to 240 chars")
    sw = r.get("swap")
    if not isinstance(sw, str) or len(sw) > 200: err(errors, where, "swap must be a string up to 200 chars")
    if style in ("meat", "fish") and not sw: err(errors, where, "meat/fish dishes need a swap for vegetarians")

def main(paths):
    files = []
    for p in paths:
        if os.path.isdir(p):
            files += sorted(os.path.join(p, f) for f in os.listdir(p) if f.endswith(".json"))
        else:
            files.append(p)
    errors, recipes, titles = [], [], collections.Counter()
    for f in files:
        try:
            data = json.load(open(f, encoding="utf-8"))
        except Exception as e:
            errors.append(f"{os.path.basename(f)}: not valid JSON: {e}"); continue
        if not isinstance(data, list):
            errors.append(f"{os.path.basename(f)}: must be a JSON array"); continue
        for i, r in enumerate(data):
            where = f"{os.path.basename(f)} #{i+1} {r.get('title', '?') if isinstance(r, dict) else '?'}"
            check_recipe(r, where, errors)
            if isinstance(r, dict):
                recipes.append(r)
                titles[re.sub(r"[^a-z0-9]", "", str(r.get("title", "")).lower())] += 1
    for t, n in titles.items():
        if n > 1:
            errors.append(f"duplicate title ({n}x): {t}")
    for e in errors:
        print("ERROR", e)
    n = len(recipes) or 1
    def pct(k): return f"{k} ({round(100*k/n)}%)"
    c = collections.Counter
    print(f"\n{len(files)} files, {len(recipes)} recipes, {len(errors)} errors")
    print("level:", dict(c(r.get("level") for r in recipes)))
    print("gourmet:", pct(sum(1 for r in recipes if r.get("gourmet") is True)))
    print("style:", dict(c(r.get("style") for r in recipes)))
    print("meals:", dict(c(m for r in recipes for m in r.get("meals", []))))
    print("<=40 min:", pct(sum(1 for r in recipes if isinstance(r.get("minutes"), int) and r["minutes"] <= 40)))
    print("cuisines:", dict(c(r.get("cuisine") for r in recipes).most_common()))
    sys.exit(1 if errors else 0)

if __name__ == "__main__":
    main(sys.argv[1:])
