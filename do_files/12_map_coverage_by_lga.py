"""
12. Map of SMC coverage by LGA, with the wards excluded for insecurity.

Run AFTER 00_master.do (Python is not called by the master):
    py "Code\\12_map_coverage_by_lga.py"

Input:  Results/NG_coverage_by_lga.csv (from 10_coverage_by_lga.do)
Output: Results/<indicator>_by_lga.png

Default map: smc_day1_received, the topline "receipt" indicator (the
percentage of eligible children whose household received SMC medicines in
the last cycle), weighted, by LGA. To map the other indicators in the CSV,
add them to MAP_INDICATORS.

Layers, bottom to top:
  1. LGA fill: sequential blue ramp, 0-100%. LGAs with no survey data are
     gray (not blank, so "no data" is not read as 0%). An LGA has no data
     when no interviewed household with a weight sits in it, including when
     its only PSUs were dropped as unfinished.
  2. Wards excluded from the sampling frame for insecurity (Security_Status
     == "HIGH" in the security assessment): red cross-hatch. That exclusion
     happened in a separate ward-level step BEFORE PSU sampling; this
     script only draws it.
  3. State outlines and names.

Boundaries: GRID3 ADM2 (LGA) boundaries grouped by state, from the Field
Atlas maps data. LGA names repeat across states, so every join uses state
AND LGA. Ward boundaries: GRID3 v3.0 for Gombe/Kaduna/Kebbi/Niger and v1.0
for Benue (v3.0 does not cover Benue), joined on (state, LGA, ward), with
alternate spellings as a fallback; wards that still do not match are
reported, not silently dropped.
"""
import json
import os

import geopandas as gpd
import matplotlib.patheffects as pe
import matplotlib.pyplot as plt
import pandas as pd
from matplotlib.colors import LinearSegmentedColormap
from matplotlib.patches import Patch
from shapely.geometry import shape

PIPELINE_ROOT = r"C:\Users\SGlazerman\Documents\GW Coverage Data Analysis\Nigeria SMC Coverage"
RESULTS_CSV = os.path.join(PIPELINE_ROOT, "Results", "NG_coverage_by_lga.csv")
OUT_DIR = os.path.join(PIPELINE_ROOT, "Results")

SAMPLE_DIR = (
    r"N:\18057_[gw_sdu]_malaria_coverage_survey\18057_[gw_sdu]_malaria_coverage_survey"
    r"\04_Research Design\04_Randomization & Sampling\Sample"
)
FIELD_ATLAS_DATA = os.path.join(SAMPLE_DIR, "Field Atlas maps", "data")
BOUNDARY_JSON = os.path.join(FIELD_ATLAS_DATA, "state_lga_boundaries.json")
WARD_V3_GEOJSON = os.path.join(FIELD_ATLAS_DATA, "GRID3_wards_v3_4states_simplified.geojson")
WARD_V1_BENUE_GEOJSON = os.path.join(FIELD_ATLAS_DATA, "GRID3_wards_v1_benue_simplified.geojson")
SECURITY_XLSX = os.path.join(SAMPLE_DIR, "GiveWell_Malaria_SDU_Security_Assessment_Current.xlsx")

MAP_INDICATORS = {
    "smc_day1_received": "SMC receipt: % of eligible children whose household received SMC in the last cycle",
}

SHOW_SECURITY_EXCLUSION = True
EXCLUSION_COLOR = "#d03b3b"
BLUE_RAMP = [
    "#cde2fb", "#b7d3f6", "#9ec5f4", "#86b6ef", "#6da7ec", "#5598e7",
    "#3987e5", "#2a78d6", "#256abf", "#1c5cab", "#184f95", "#104281", "#0d366b",
]
CMAP = LinearSegmentedColormap.from_list("ipa_blue_seq", BLUE_RAMP)
NO_DATA_COLOR = "#e1e0d9"
PRIMARY_INK = "#0b0b0b"
SECONDARY_INK = "#52514e"

FOOTNOTE = (
    "Weighted estimates; preliminary (Phase 2 fieldwork not finished; unfinished PSUs excluded). "
    "Reference cycle: cycle 3 (cycle 2 in Gombe). Gray = no survey data."
)


def normalize_name(s):
    return "".join(ch for ch in str(s).strip().upper() if ch.isalnum())


def load_boundaries():
    with open(BOUNDARY_JSON, encoding="utf-8") as f:
        data = json.load(f)
    states = gpd.GeoDataFrame(
        [{"state_name": s, "geometry": shape(feat["geometry"])} for s, feat in data["states"].items()],
        crs="EPSG:4326",
    )
    lga_rows = []
    for state, feats in data["lgas"].items():
        for feat in feats:
            lga_rows.append({
                "state_name": state,
                "lga_name": feat["properties"]["name"],
                "geometry": shape(feat["geometry"]),
            })
    return states, gpd.GeoDataFrame(lga_rows, crs="EPSG:4326")


def split_alts(s):
    if not isinstance(s, str) or not s.strip():
        return []
    return [p.strip() for p in s.split(",") if p.strip()]


def load_security_exclusion_wards():
    for path in (WARD_V3_GEOJSON, WARD_V1_BENUE_GEOJSON, SECURITY_XLSX):
        if not os.path.exists(path):
            raise FileNotFoundError(f"{path} not found")

    high = pd.read_excel(SECURITY_XLSX, sheet_name="SDU_Security")
    high = high[high["Security_Status"].astype(str).str.strip().str.upper() == "HIGH"].copy()
    high["_key"] = (
        high["State"].apply(normalize_name) + "|"
        + high["LGA"].apply(normalize_name) + "|"
        + high["Ward"].apply(normalize_name)
    )
    high = high.drop_duplicates(subset="_key", keep="first")

    v3 = gpd.read_file(WARD_V3_GEOJSON)[["state", "lga", "ward", "ward_alt_names", "lga_alt_names", "geometry"]].rename(
        columns={"state": "_state", "lga": "_lga", "ward": "_ward", "ward_alt_names": "_ward_alt", "lga_alt_names": "_lga_alt"}
    )
    v1 = gpd.read_file(WARD_V1_BENUE_GEOJSON)[["statename", "lganame", "wardname", "geometry"]].rename(
        columns={"statename": "_state", "lganame": "_lga", "wardname": "_ward"}
    )
    v1["_ward_alt"] = ""
    v1["_lga_alt"] = ""
    wards = gpd.GeoDataFrame(pd.concat([v3, v1], ignore_index=True), crs="EPSG:4326")

    # Every (LGA name or alternate) x (ward name or alternate) is a candidate
    # key pointing at the same polygon.
    key_rows = []
    for idx, row in wards.iterrows():
        seen = set()
        for lga_c in [row["_lga"]] + split_alts(row["_lga_alt"]):
            for ward_c in [row["_ward"]] + split_alts(row["_ward_alt"]):
                key = normalize_name(row["_state"]) + "|" + normalize_name(lga_c) + "|" + normalize_name(ward_c)
                if key not in seen:
                    seen.add(key)
                    key_rows.append({"_key": key, "_row_idx": idx})
    key_lookup = pd.DataFrame(key_rows).drop_duplicates(subset="_key", keep="first")

    matches = high[["_key", "State", "LGA", "Ward"]].merge(key_lookup, on="_key", how="inner")
    matched = wards.loc[matches["_row_idx"].unique()].copy()
    unmatched = high.loc[~high["_key"].isin(set(matches["_key"])), ["State", "LGA", "Ward"]]
    print(f"Security exclusion overlay: matched {matches['_key'].nunique()} of {len(high)} HIGH-security wards to a boundary polygon.")
    if len(unmatched):
        print(f"WARNING: {len(unmatched)} HIGH-security ward(s) did not match any ward polygon and are MISSING from the overlay:")
        for _, r in unmatched.iterrows():
            print("   unmatched:", (r["State"], r["LGA"], r["Ward"]))
    return gpd.GeoDataFrame(matched, crs="EPSG:4326")


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    df = pd.read_csv(RESULTS_CSV)
    states_gdf, lgas_gdf = load_boundaries()
    exclusion_wards = load_security_exclusion_wards() if SHOW_SECURITY_EXCLUSION else None

    lgas_gdf["_key"] = lgas_gdf["state_name"].apply(normalize_name) + "|" + lgas_gdf["lga_name"].apply(normalize_name)
    df["_key"] = df["state_name"].apply(normalize_name) + "|" + df["lga_name"].apply(normalize_name)

    # Survey LGAs that match no boundary polygon would silently vanish from
    # the map, so list them.
    unmatched = sorted(
        df.loc[~df["_key"].isin(set(lgas_gdf["_key"])), ["state_name", "lga_name"]]
        .drop_duplicates().apply(tuple, axis=1)
    )
    if unmatched:
        print(f"WARNING: {len(unmatched)} (state, LGA) pair(s) in the survey data match no boundary polygon and will be MISSING from the map:")
        for pair in unmatched:
            print("   survey-only:", pair)

    # The study states only; other states' LGAs would be mostly empty gray.
    study_states = sorted(df["state_name"].unique())
    lgas_gdf = lgas_gdf[lgas_gdf["state_name"].isin(study_states)].copy()
    states_gdf = states_gdf[states_gdf["state_name"].isin(study_states)].copy()
    if exclusion_wards is not None:
        exclusion_wards = exclusion_wards[exclusion_wards["_state"].isin(study_states)]

    for indicator, label in MAP_INDICATORS.items():
        sub = df.loc[df["indicator"] == indicator, ["_key", "pct", "n", "n_psu"]]
        merged = lgas_gdf.merge(sub, on="_key", how="left")
        has_data = merged["pct"].notna()

        fig, ax = plt.subplots(figsize=(10, 10))
        if (~has_data).any():
            merged.loc[~has_data].plot(ax=ax, color=NO_DATA_COLOR, edgecolor="white", linewidth=0.3)
        if has_data.any():
            merged.loc[has_data].plot(
                column="pct", ax=ax, cmap=CMAP, vmin=0, vmax=100,
                edgecolor="white", linewidth=0.3,
                legend=True, legend_kwds={"label": "Weighted % of eligible children", "shrink": 0.6},
            )
        if exclusion_wards is not None and len(exclusion_wards):
            exclusion_wards.plot(
                ax=ax, facecolor=EXCLUSION_COLOR, alpha=0.65, edgecolor=PRIMARY_INK,
                linewidth=0.4, hatch="xxxx",
            )
        states_gdf.boundary.plot(ax=ax, color=PRIMARY_INK, linewidth=1.1)
        for _, row in states_gdf.iterrows():
            pt = row["geometry"].representative_point()
            txt = ax.annotate(
                row["state_name"], xy=(pt.x, pt.y), ha="center", va="center",
                fontsize=11, fontweight="bold", color=PRIMARY_INK,
            )
            txt.set_path_effects([pe.withStroke(linewidth=2.5, foreground="white")])

        handles = [Patch(facecolor=NO_DATA_COLOR, edgecolor="white", label="No survey data")]
        if exclusion_wards is not None and len(exclusion_wards):
            handles.append(Patch(facecolor=EXCLUSION_COLOR, alpha=0.65, edgecolor=PRIMARY_INK,
                                 hatch="xxxx", label="Wards excluded from sampling (insecurity)"))
        ax.legend(handles=handles, loc="lower left", frameon=False, fontsize=8)
        ax.set_title(label, fontsize=12, color=PRIMARY_INK, wrap=True)
        ax.set_axis_off()
        ax.text(0.5, 0.0, FOOTNOTE, transform=ax.transAxes, ha="center", va="top",
                fontsize=7.5, color=SECONDARY_INK)

        out_path = os.path.join(OUT_DIR, f"{indicator}_by_lga.png")
        fig.savefig(out_path, dpi=200, bbox_inches="tight")
        plt.close(fig)
        print(f"Wrote {out_path} ({has_data.sum()} of {len(merged)} LGAs in the study states have data).")


if __name__ == "__main__":
    main()
