import csv
import re
import sys
from pathlib import Path

EXCEL_CSV = Path(__file__).parent.parent / "Excels" / "Salesforce Parent-Child account Mapping- Updated(B2B ClientDetails Along With Ch).csv"
SF_CSV = Path(__file__).parent / "sf_accounts.csv"
OUTPUT_MATCHED = Path(__file__).parent / "matched_accounts.csv"
OUTPUT_UNMATCHED = Path(__file__).parent / "unmatched_accounts.csv"


def normalize(name: str) -> str:
    if not name:
        return ""
    name = name.lower().lstrip("?").strip()
    name = re.sub(r"[,\-\.]", " ", name)
    name = re.sub(r"\s+", " ", name).strip()
    return name


def normalize_loose(name: str) -> str:
    """Normalize + strip common legal suffixes (PVT LTD / PRIVATE LIMITED etc.)."""
    name = normalize(name)
    for pattern in [
        r"\bprivate limited\b", r"\bpvt ltd\b", r"\bpvt\b",
        r"\blimited\b", r"\bltd\b", r"\bllp\b", r"\bllc\b",
    ]:
        name = re.sub(pattern, "", name)
    return re.sub(r"\s+", " ", name).strip()


def load_sf_accounts(path: Path) -> dict[str, list[dict]]:
    """Returns normalized_name -> list of {Id, Name}.
    Skips any leading non-CSV lines emitted by the SF CLI."""
    index: dict[str, list[dict]] = {}
    with open(path, encoding="utf-8-sig") as f:
        lines = f.readlines()
    # Find where the actual CSV header starts
    start = next((i for i, l in enumerate(lines) if l.strip().startswith("Id,")), 0)
    reader = csv.DictReader(lines[start:])
    for row in reader:
        name = row.get("Name", "").strip()
        # Strip leading '?' artifacts from Salesforce export
        name = name.lstrip("?").strip()
        if not name:
            continue
        key = normalize(name)
        index.setdefault(key, []).append({"Id": row["Id"], "Name": name})
    return index


def load_excel_rows(path: Path) -> list[dict]:
    rows = []
    for enc in ("utf-8-sig", "cp1252", "latin-1"):
        try:
            with open(path, encoding=enc) as f:
                reader = csv.DictReader(f)
                for row in reader:
                    rows.append(row)
            break
        except (UnicodeDecodeError, UnicodeError):
            rows = []
            continue
    return rows


def best_name(row: dict) -> str:
    """Pick the best non-empty name from the excel row."""
    for col in ("registered_name", "brand_name", "display_name", "customer_communication_name"):
        val = row.get(col, "").strip()
        if val:
            return val
    return ""


def main():
    from collections import Counter

    print(f"Loading Salesforce accounts from: {SF_CSV}")
    sf_index = load_sf_accounts(SF_CSV)
    # Build loose index for secondary pass
    sf_loose: dict[str, list[dict]] = {}
    for key, hits in sf_index.items():
        loose_key = normalize_loose(key)
        if loose_key:
            for hit in hits:
                sf_loose.setdefault(loose_key, []).append(hit)
    print(f"  → {len(sf_index)} unique names (strict) | {len(sf_loose)} (loose) from {SF_CSV.name}")

    print(f"\nLoading Excel rows from: {EXCEL_CSV.name}")
    excel_rows = load_excel_rows(EXCEL_CSV)
    print(f"  → {len(excel_rows)} rows")

    matched_exact = []     # strict normalized match
    matched_loose = []     # only matched after stripping PVT LTD / PRIVATE LIMITED
    unmatched = []

    for row in excel_rows:
        name = best_name(row)
        key = normalize(name)

        if not key:
            continue

        base = {
            "ClientMasterID": row.get("ClientMasterID", ""),
            "ClientBusinessAccountId": row.get("ClientBusinessAccountId", ""),
            "Account_type": row.get("Account type", ""),
            "Excel_Name": name,
        }

        sf_hits = sf_index.get(key)
        if sf_hits:
            for hit in sf_hits:
                matched_exact.append({**base, "Match_Type": "Exact/Normalized", "SF_Name": hit["Name"], "SF_Id": hit["Id"]})
        else:
            loose_key = normalize_loose(key)
            sf_hits_loose = sf_loose.get(loose_key) if loose_key else None
            if sf_hits_loose:
                seen_ids = set()
                for hit in sf_hits_loose:
                    if hit["Id"] not in seen_ids:
                        seen_ids.add(hit["Id"])
                        matched_loose.append({**base, "Match_Type": "Loose (PVT/Ltd variant)", "SF_Name": hit["Name"], "SF_Id": hit["Id"]})
            else:
                unmatched.append({**base, "Normalized_Key": key})

    all_matched = matched_exact + matched_loose

    print(f"\n{'='*60}")
    print(f"RESULTS")
    print(f"{'='*60}")
    print(f"  Exact/Normalized matches   : {len(matched_exact):,}")
    print(f"  Loose matches (PVT/Ltd)    : {len(matched_loose):,}")
    print(f"  Total MATCHED              : {len(all_matched):,}")
    print(f"  NOT found in sandbox       : {len(unmatched):,}")
    print(f"  Total processed            : {len(all_matched) + len(unmatched):,}")

    match_fields = ["ClientMasterID", "ClientBusinessAccountId", "Account_type", "Excel_Name", "Match_Type", "SF_Name", "SF_Id"]
    with open(OUTPUT_MATCHED, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=match_fields)
        writer.writeheader()
        writer.writerows(all_matched)

    with open(OUTPUT_UNMATCHED, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=["ClientMasterID", "ClientBusinessAccountId", "Account_type", "Excel_Name", "Normalized_Key"])
        writer.writeheader()
        writer.writerows(unmatched)

    print(f"\nOutput files:")
    print(f"  Matched   → {OUTPUT_MATCHED}")
    print(f"  Unmatched → {OUTPUT_UNMATCHED}")

    m_types = Counter(r["Account_type"] for r in all_matched)
    u_types = Counter(r["Account_type"] for r in unmatched)
    print(f"\nMatched by type  : {dict(m_types)}")
    print(f"Unmatched by type: {dict(u_types)}")


if __name__ == "__main__":
    main()
