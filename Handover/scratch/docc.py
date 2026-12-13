import json, sys
def decl(tokens): return "".join(t.get("text","") for t in tokens)
for path in sys.argv[1:]:
    d = json.load(open(path))
    print("=" * 8, d["metadata"].get("title"), "|", ", ".join(f'{p["name"]} {p.get("introducedAt","")}' for p in d["metadata"].get("platforms", [])))
    for sec in d.get("primaryContentSections", []):
        if sec.get("kind") == "declarations":
            for dd in sec["declarations"]: print(decl(dd["tokens"]))
    print("abstract:", "".join(a.get("text","") for a in d.get("abstract", [])))
    refs = d.get("references", {})
    for sec in d.get("topicSections", []):
        print("--", sec.get("title"))
        for ident in sec.get("identifiers", []):
            r = refs.get(ident, {})
            print("   ", decl(r.get("fragments", [])) or r.get("title"), "|", "".join(a.get("text","") for a in r.get("abstract", []))[:140], "|", r.get("url",""))
    for sec in d.get("relationshipsSections", []):
        print("rel", sec.get("title"), [refs.get(i, {}).get("title") for i in sec.get("identifiers", [])])
