# Questions for the SMC Nigeria team

Open questions about the survey data, as of 21 Nov 2026. Add new questions at the top of the
relevant section, with the date, and record the answer under the question when it comes in.

## Security exclusions and fieldwork dates

1. **Dates for security field exclusions.** For each PSU replaced because the PSU or the route to
   it was unsafe (replacement reasons 1 and 2, and PSUs whose field note describes insecurity):
   on what date was the PSU visited or an attempt made to visit it, and the date it was judged
   insecure? Is there a log by PSU?
   *Why it matters:* the geospatial exclusion model needs conflict and crop conditions around the
   attempt date. The data only give interview dates in the PSUs we reached.
2. **Why work stopped in the PSUs partly worked.** Nine security-excluded PSUs have listing or
   interviews. The data already give the dates of the work: listing dates for all nine (15 Sep to
   15 Oct 2026) and interview dates for six (19 Sep to 16 Oct). What the data do not give: on what
   date was each PSU judged insecure and the work stopped, and why? Three have a listing but no
   interviews. In four, interviews began 11 to 17 days after the listing; was the team returning
   after a pause?
3. **Nature of the insecurity.** Did supervisors record why a PSU was unsafe (banditry, kidnapping,
   a road closure, flooding)? Is there more detail than the replacement reason code and the
   free-text note?
4. **Campaign access.** Did the SMC campaign reach the security-excluded PSUs and wards in each cycle? Do the implementing partners or state malaria programmes have reports of areas that distributors could not reach, by ward or LGA and cycle? *Why it matters:* it tests whether areas unsafe for survey teams were also unreachable for distributors, which decides whether zero coverage is a defensible bound.

## Replacement and tracker records

6. **Reason codes.** Five replaced PSUs have no reason code recorded. What were the reasons?
7. **Back-coded reasons.** Nine PSUs replaced for reason 3 or 4 (no eligible households or an
   institution) have field notes describing insecurity or access problems, and were counted as
   security exclusions. Should they be?
8. **Refused entry and outside the state.** Two PSUs were replaced for refused entry (reason 5)
   and one for being outside the state (reason 6). Were any of these security related?
9. **Reserve PSUs outside the field tracker.** Five reserve PSUs were fielded but are not in the
   tracker and name no original PSU. Which PSUs did they replace? Thirteen Niger replacement PSUs
   (nine of them listed) are missing from the PSU code crosswalk with BGC. Where are their
   boundaries?
10. **PSU locations.** Are the frame polygons the places the teams actually worked, or were any
    PSUs relocated within the area?

## Households and weights

11. **Surveyed but not listed.** Why are 10 surveyed households not in the listing? Which record
    is right? They currently get no design weight.
12. **Selected households never visited.** How were never-visited selected households handled in
    the field, and is it right to count them as nonrespondents? (Currently
    `count_unvisited_as_nonresp = 1`.)
