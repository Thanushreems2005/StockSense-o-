
"""
StockSense O - Loader Validation

Implements loader checks L-01 through L-21.

Normalization functions work on copies of input records.
Validation functions do not modify source records.

Date intervals use half-open semantics: [start_date, end_date).
"""

import re
from collections import defaultdict
from datetime import date, datetime, timedelta

from src.recipe_hash import HASH_VERSION, generate_recipe_hash


# =========================================================
# Shared helpers
# =========================================================

FAKE_NULL_VALUES = {"na", "null", "-", "?", "-1", "9999"}


def _is_missing_text(value):
    return value is None or (
        isinstance(value, str) and not value.strip()
    )


def _to_date(value):
    """Convert a date or ISO date string to date; preserve None."""
    if value is None:
        return None
    if isinstance(value, datetime):
        raise TypeError("Use date values, not datetime values.")
    if isinstance(value, date):
        return value
    if isinstance(value, str):
        return date.fromisoformat(value.strip())
    raise TypeError("Date values must be date objects, ISO strings, or None.")


def _require_date(value, field_name):
    result = _to_date(value)
    if result is None:
        raise ValueError(f"{field_name} is required.")
    return result


# =========================================================
# L-01: General text normalization
# =========================================================

def normalize_text_value(value):
    if value is None:
        return None
    if not isinstance(value, str):
        raise TypeError("normalize_text_value expects a string or None.")

    cleaned = re.sub(r" {2,}", " ", value.strip())
    return None if cleaned.casefold() in FAKE_NULL_VALUES else cleaned


def normalize_store_records(records, columns, normalize_store_codes=False):
    normalized_records = []
    fake_null_counts = {column: 0 for column in columns}

    for record in records:
        normalized = record.copy()

        for column in columns:
            if column not in normalized:
                continue

            original = normalized[column]
            if (
                isinstance(original, str)
                and original.strip().casefold() in FAKE_NULL_VALUES
            ):
                fake_null_counts[column] += 1

            normalized[column] = normalize_text_value(original)

        if normalize_store_codes and "store_code" in normalized:
            normalized["store_code"] = normalize_store_code(
                normalized["store_code"]
            )

        normalized_records.append(normalized)

    return normalized_records, fake_null_counts


# =========================================================
# L-02: Store code validation
# =========================================================

def validate_store_codes(records):
    missing = []
    exact_groups = defaultdict(list)
    normalized_groups = defaultdict(list)

    for record in records:
        store_id = record.get("store_id")
        code = record.get("store_code")

        if _is_missing_text(code):
            missing.append(store_id)
            continue
        if not isinstance(code, str):
            raise TypeError("store_code must be a string or None.")

        exact_groups[code].append(code)
        normalized_groups[code.strip().casefold()].append(code)

    return {
        "missing": missing,
        "duplicates": [
            values for values in exact_groups.values() if len(values) > 1
        ],
        "normalized_collisions": [
            values
            for values in normalized_groups.values()
            if len(values) > 1 and len(set(values)) > 1
        ],
    }


# =========================================================
# L-03: Store code normalization
# =========================================================

def normalize_store_code(value):
    if value is None:
        return None
    if not isinstance(value, str):
        raise TypeError("store_code must be a string or None.")
    value = value.strip()
    return value.upper() if value else None


# =========================================================
# L-04: Store name fallback
# =========================================================

def apply_store_name_fallback(records):
    normalized_records = []
    fallback_log = []

    for record in records:
        normalized = record.copy()
        if _is_missing_text(normalized.get("store_name")):
            store_code = normalized.get("store_code")
            if store_code is not None:
                normalized["store_name"] = store_code
                fallback_log.append({
                    "store_id": normalized.get("store_id"),
                    "store_code": store_code,
                })
        normalized_records.append(normalized)

    return normalized_records, fallback_log


# =========================================================
# L-05: City reference validation
# =========================================================

def validate_city_names(records, reference_cities):
    normalized_reference = {
        city.strip().casefold()
        for city in reference_cities
        if isinstance(city, str) and city.strip()
    }

    report = []
    for record in records:
        city = record.get("city")
        if city is None:
            continue
        if not isinstance(city, str):
            raise TypeError("city must be a string or None.")

        cleaned = city.strip()
        if cleaned and cleaned.casefold() not in normalized_reference:
            report.append({
                "store_id": record.get("store_id"),
                "city": city,
            })

    return report


# =========================================================
# L-06: Clustering definition consistency
# =========================================================

def validate_clustering_definitions(records):
    definitions = {}

    for record in records:
        version = record.get("clustering_version")
        if version is None:
            raise ValueError("clustering_version cannot be missing.")

        definition = (
            record.get("definition_ref"),
            record.get("definition_hash"),
        )

        if version in definitions and definitions[version] != definition:
            raise ValueError(
                f"Inconsistent clustering definition for version: {version}"
            )
        definitions[version] = definition

    return True


# =========================================================
# L-07: Clustering version immutability and run manifest
# =========================================================

def validate_clustering_version_immutability(
    version,
    existing_definition_hash,
    incoming_definition_hash,
    used_versions,
    existing_definition_ref=None,
    incoming_definition_ref=None,
):
    if version in used_versions:
        if (
            existing_definition_hash != incoming_definition_hash
            or existing_definition_ref != incoming_definition_ref
        ):
            raise ValueError(
                f"Clustering version {version} has already been used "
                "and its definition cannot be modified."
            )
    return True


def validate_run_manifest(
    manifest,
    expected_clustering_version,
    expected_definition_hash,
):
    if not manifest.get("clustering_version"):
        raise ValueError("Run manifest must contain a clustering_version.")
    if not manifest.get("definition_hash"):
        raise ValueError("Run manifest must contain a definition_hash.")
    if manifest["clustering_version"] != expected_clustering_version:
        raise ValueError("Run manifest clustering_version does not match.")
    if manifest["definition_hash"] != expected_definition_hash:
        raise ValueError("Run manifest definition_hash does not match.")
    return True


# =========================================================
# L-08: Store membership coverage
# =========================================================

def validate_store_memberships(required_stores, memberships, clustering_version):
    if not clustering_version:
        raise ValueError("clustering_version is required.")

    assigned = {
        record.get("store_id")
        for record in memberships
        if record.get("clustering_version") == clustering_version
        and record.get("store_id") is not None
    }
    return sorted(set(required_stores) - assigned)


def validate_membership_date_coverage(
    store_id,
    memberships,
    clustering_version,
    run_start_date,
    run_end_date,
):
    run_start = _require_date(run_start_date, "run_start_date")
    run_end = _require_date(run_end_date, "run_end_date")

    if run_end <= run_start:
        raise ValueError("Run end date must be after run start date.")

    periods = []
    for record in memberships:
        if (
            record.get("store_id") != store_id
            or record.get("clustering_version") != clustering_version
        ):
            continue

        start = _require_date(record.get("start_date"), "membership start_date")
        # Read the end date as optional so NULL can mean open-ended.
        end = _to_date(record.get("end_date"))
        # NULL end date means open-ended: it counts as covering up to the run end (half-open ranges).
        effective_end = run_end if end is None else end

        # Only a supplied end date must be after the start date.
        if end is not None and end <= start:
            raise ValueError("Membership end date must be after start date.")

        # Overlap and gap detection use the effective end.
        if start < run_end and effective_end > run_start:
            periods.append((start, effective_end))

    if not periods:
        raise ValueError(
            f"Store {store_id} has no membership covering the run period."
        )

    periods.sort()
    covered_until = run_start

    for start, end in periods:
        if start > covered_until:
            raise ValueError(
                f"Store {store_id} has a membership coverage gap "
                f"starting at {covered_until}."
            )
        covered_until = max(covered_until, end)
        if covered_until >= run_end:
            return True

    raise ValueError(
        f"Store {store_id} membership does not cover the entire run period."
    )


# =========================================================
# L-09: Overlapping status-history events
# =========================================================

def find_overlapping_status_events(records):
    grouped = defaultdict(list)

    for index, record in enumerate(records):
        start = _require_date(record.get("start_date"), "status start_date")
        end = _to_date(record.get("end_date"))

        if end is not None and end <= start:
            raise ValueError("end_date must be later than start_date.")

        key = (record.get("store_id"), record.get("event_type"))
        grouped[key].append({
            "index": index,
            "record": record,
            "start": start,
            "end": end,
        })

    overlaps = []
    for events in grouped.values():
        events.sort(key=lambda item: item["start"])

        for i, first in enumerate(events):
            for second in events[i + 1:]:
                if (
                    first["end"] is not None
                    and first["end"] <= second["start"]
                ):
                    break

                overlaps.append({
                    "first_index": first["index"],
                    "second_index": second["index"],
                    "first_event": first["record"],
                    "second_event": second["record"],
                })

    return overlaps


# =========================================================
# L-10: Status events after store closure
# =========================================================

def validate_status_events_against_store_closure(events, stores):
    closure_dates = {}

    for store in stores:
        store_id = store.get("store_id")
        closed_on = _to_date(store.get("closed_on"))
        if closed_on is not None:
            closure_dates[store_id] = closed_on

    violations = []
    for event in events:
        start = _require_date(event.get("start_date"), "status event start_date")
        closed_on = closure_dates.get(event.get("store_id"))

        if closed_on is not None and start > closed_on:
            violations.append({
                "store_id": event.get("store_id"),
                "start_date": start,
                "closed_on": closed_on,
            })

    if violations:
        raise ValueError(
            f"Status events start after store closure: {violations}"
        )
    return True


# =========================================================
# L-11: Stale open status-history events (flag only)
# =========================================================

def find_stale_open_status_events(
    status_events,
    reference_date,
    threshold_days=30,
):
    reference = _require_date(reference_date, "reference_date")

    if (
        not isinstance(threshold_days, int)
        or isinstance(threshold_days, bool)
        or threshold_days < 0
    ):
        raise ValueError("threshold_days must be a non-negative integer.")

    stale = []
    for event in status_events:
        if event.get("end_date") is not None:
            continue

        start = _require_date(
            event.get("start_date"),
            "open-ended status event start_date",
        )
        if (reference - start).days > threshold_days:
            stale.append(event)

    return stale


# =========================================================
# L-12: Evidence for demand-changing status events
# =========================================================


def report_weak_status_event_evidence(
    events,
    evidence_fields,
    action_field="demand_action",
    demand_changing_actions=("EXCLUDE", "ADJUST"),
):
    """
    Report EXCLUDE/ADJUST events with missing or incomplete evidence.

    evidence_fields must be supplied from the approved source schema.
    A field is considered populated when it is not None and, for strings,
    is not blank. This check reports; it does not reject or alter records.
    """
    if not evidence_fields:
        raise ValueError("Provide the approved evidence_fields for L-12.")

    report = []
    actions = {
        str(value).strip().upper()
        for value in demand_changing_actions
    }

    for index, event in enumerate(events):
        action = event.get(action_field)

        if not isinstance(action, str) or action.strip().upper() not in actions:
            continue

        missing_fields = [
            field
            for field in evidence_fields
            if event.get(field) is None
            or (
                isinstance(event.get(field), str)
                and not event[field].strip()
            )
        ]

        if missing_fields:
            report.append({
                "index": index,
                "store_id": event.get("store_id"),
                "action": action,
                "missing_evidence_fields": missing_fields,
            })

    return report

# =========================================================
# L-13: Convert inclusive source season end to exclusive
# =========================================================

def convert_inclusive_season_end_dates(
    seasons,
    end_date_field="end_date",
):
    """
    Convert source inclusive end dates to exclusive end dates by adding
    one calendar day. Returns copied records and a conversion log.

    Do not call this repeatedly on already-converted records.
    """
    converted = []
    conversion_log = []

    for index, season in enumerate(seasons):
        record = season.copy()
        source_end = _require_date(
            record.get(end_date_field),
            end_date_field,
        )
        exclusive_end = source_end + timedelta(days=1)
        record[end_date_field] = exclusive_end

        conversion_log.append({
            "index": index,
            "season_id": record.get("season_id"),
            "inclusive_end_date": source_end,
            "exclusive_end_date": exclusive_end,
        })
        converted.append(record)

    return converted, conversion_log


# =========================================================
# L-14: Comparable-season references and cycle detection
# =========================================================

def validate_comparable_season_chains(
    seasons,
    id_field="season_id",
    comparable_field="comparable_season_id",
):
    """
    Reject missing target seasons and cycles in comparable-season links.
    Each season may point to zero or one comparable season.
    """
    by_id = {}
    for season in seasons:
        season_id = season.get(id_field)
        if season_id is None:
            raise ValueError("season_id cannot be missing.")
        if season_id in by_id:
            raise ValueError(f"Duplicate season_id: {season_id}")
        by_id[season_id] = season

    for season_id, season in by_id.items():
        target = season.get(comparable_field)
        if target is not None and target not in by_id:
            raise ValueError(
                f"Season {season_id} references missing comparable season {target}."
            )

    completed = set()

    for starting_id in by_id:
        current = starting_id
        path = set()

        while current is not None and current not in completed:
            if current in path:
                raise ValueError(
                    f"Comparable-season cycle detected involving {current}."
                )
            path.add(current)
            current = by_id[current].get(comparable_field)

        completed.update(path)

    return True


# =========================================================
# L-15: Category hierarchy depth
# =========================================================

def validate_category_hierarchy(
    categories,
    id_field="category_id",
    parent_field="parent_category_id",
    max_depth=2,
):
    """
    Validate category parent references, reject cycles, and reject
    hierarchies deeper than max_depth.

    Root categories have depth 1; their children have depth 2.
    """
    if not isinstance(max_depth, int) or isinstance(max_depth, bool) or max_depth < 1:
        raise ValueError("max_depth must be a positive integer.")

    by_id = {}
    for category in categories:
        category_id = category.get(id_field)
        if category_id is None:
            raise ValueError("category_id cannot be missing.")
        if category_id in by_id:
            raise ValueError(f"Duplicate category_id: {category_id}")
        by_id[category_id] = category

    for category_id, category in by_id.items():
        parent_id = category.get(parent_field)
        if parent_id is not None and parent_id not in by_id:
            raise ValueError(
                f"Category {category_id} references missing parent {parent_id}."
            )

    depths = {}

    def get_depth(category_id, path):
        if category_id in depths:
            return depths[category_id]
        if category_id in path:
            raise ValueError(
                f"Category hierarchy cycle detected involving {category_id}."
            )

        parent_id = by_id[category_id].get(parent_field)
        if parent_id is None:
            depth = 1
        else:
            depth = 1 + get_depth(parent_id, path | {category_id})

        depths[category_id] = depth
        return depth

    for category_id in by_id:
        depth = get_depth(category_id, set())
        if depth > max_depth:
            raise ValueError(
                f"Category {category_id} has hierarchy depth {depth}; "
                f"maximum allowed is {max_depth}."
            )

    return True


# =========================================================
# L-16: Recipes must use leaf categories
# =========================================================

def find_recipes_on_non_leaf_categories(
    recipes,
    categories,
    recipe_category_field="category_id",
    category_id_field="category_id",
    parent_field="parent_category_id",
):
    """
    Flag recipes assigned to categories that have child categories.
    Does not reassign or modify recipes.
    """
    category_ids = {
        category.get(category_id_field)
        for category in categories
        if category.get(category_id_field) is not None
    }
    parent_ids = {
        category.get(parent_field)
        for category in categories
        if category.get(parent_field) is not None
    }

    report = []
    for index, recipe in enumerate(recipes):
        category_id = recipe.get(recipe_category_field)

        if category_id not in category_ids:
            report.append({
                "index": index,
                "recipe_id": recipe.get("recipe_id"),
                "category_id": category_id,
                "issue": "missing_category",
            })
        elif category_id in parent_ids:
            report.append({
                "index": index,
                "recipe_id": recipe.get("recipe_id"),
                "category_id": category_id,
                "issue": "non_leaf_category",
            })

    return report


# =========================================================
# L-17: Recompute and compare recipe attribute hashes
# =========================================================

def validate_recipe_attribute_hashes(
    recipes,
    hash_field="attribute_hash",
    version_field="hash_version",
):
    """
    Recompute each recipe hash using the frozen recipe-hash contract.
    Reject missing/mismatched hashes and unsupported hash versions.
    """
    for index, recipe in enumerate(recipes):
        category_id = recipe.get("category_id")
        attributes = recipe.get("attributes")
        stored_hash = recipe.get(hash_field)
        stored_version = recipe.get(version_field)

        if stored_version != HASH_VERSION:
            raise ValueError(
                f"Recipe at index {index} has hash_version "
                f"{stored_version!r}; expected {HASH_VERSION}."
            )

        if not isinstance(stored_hash, str) or not stored_hash:
            raise ValueError(
                f"Recipe at index {index} has a missing attribute hash."
            )

        calculated_hash = generate_recipe_hash(
            category_id=category_id,
            attributes=attributes,
        )

        if stored_hash != calculated_hash:
            raise ValueError(
                f"Recipe at index {index} has an attribute_hash mismatch."
            )

    return True


# =========================================================
# L-18: Reject colour/size keys in recipe attributes
# =========================================================

FORBIDDEN_RECIPE_ATTRIBUTE_KEYS = {"colour", "color", "size"}


def find_forbidden_recipe_attribute_keys(recipes):
    """
    Find forbidden keys at any nesting level.
    Key comparison is trimmed and case-insensitive.
    """
    report = []

    def inspect(value, path):
        found = []
        if isinstance(value, dict):
            for key, child in value.items():
                if isinstance(key, str):
                    normalized_key = key.strip().casefold()
                    if normalized_key in FORBIDDEN_RECIPE_ATTRIBUTE_KEYS:
                        found.append(".".join(path + [key]))
                found.extend(inspect(child, path + [str(key)]))
        elif isinstance(value, list):
            for index, child in enumerate(value):
                found.extend(inspect(child, path + [str(index)]))
        return found

    for index, recipe in enumerate(recipes):
        keys = inspect(recipe.get("attributes"), [])
        if keys:
            report.append({
                "index": index,
                "recipe_id": recipe.get("recipe_id"),
                "forbidden_keys": keys,
            })

    return report


def validate_recipe_attribute_keys(recipes):
    report = find_forbidden_recipe_attribute_keys(recipes)
    if report:
        raise ValueError(f"Forbidden recipe attribute keys found: {report}")
    return True


# =========================================================
# L-19: Normalize SKU colour/size before uniqueness checks
# =========================================================

def normalize_sku_variants(skus):
    """
    Colour: trim and lowercase.
    Size: trim; preserve case pending the documented case-rule decision.
    Missing/blank values are reported as None, not silently invented.
    """
    normalized = []

    for sku in skus:
        record = sku.copy()

        colour = record.get("colour")
        if colour is not None and not isinstance(colour, str):
            raise TypeError("SKU colour must be a string or None.")
        record["colour"] = (
            colour.strip().lower()
            if isinstance(colour, str) and colour.strip()
            else None
        )

        size = record.get("size")
        if size is not None and not isinstance(size, str):
            raise TypeError("SKU size must be a string or None.")
        record["size"] = (
            size.strip()
            if isinstance(size, str) and size.strip()
            else None
        )

        normalized.append(record)

    return normalized


def find_sku_variant_collisions(skus):
    """
    Report duplicate recipe_id + normalized colour + normalized size
    combinations. Missing values are not treated as valid variants.
    """
    normalized = normalize_sku_variants(skus)
    groups = defaultdict(list)

    for record in normalized:
        recipe_id = record.get("recipe_id")
        colour = record.get("colour")
        size = record.get("size")

        if recipe_id is None or colour is None or size is None:
            continue

        key = (recipe_id, colour, size)
        groups[key].append(record.get("sku_id", record.get("sku_code")))

    return [
        {
            "recipe_id": key[0],
            "colour": key[1],
            "size": key[2],
            "sku_identifiers": identifiers,
        }
        for key, identifiers in groups.items()
        if len(identifiers) > 1
    ]


# =========================================================
# L-20: Missing and duplicate SKU codes
# =========================================================

def validate_sku_codes(skus):
    missing = []
    groups = defaultdict(list)

    for sku in skus:
        sku_id = sku.get("sku_id")
        code = sku.get("sku_code")

        if _is_missing_text(code):
            missing.append(sku_id)
            continue
        if not isinstance(code, str):
            raise TypeError("sku_code must be a string or None.")

        groups[code].append(code)

    return {
        "missing": missing,
        "duplicates": [
            values for values in groups.values() if len(values) > 1
        ],
    }


# =========================================================
# L-21: Half-open date-range consistency
# =========================================================

def validate_half_open_date_ranges(records, range_fields):
    """
    Validate configured date-range field pairs.

    range_fields is an iterable of (start_field, end_field) pairs.
    Both endpoints must be present and end must be later than start.
    End dates are interpreted as exclusive. Adjacent ranges are valid.
    This function does not guess whether a source end date was inclusive;
    source conversion belongs to L-13.
    """
    if not range_fields:
        raise ValueError("At least one date-range field pair is required.")

    for index, record in enumerate(records):
        for start_field, end_field in range_fields:
            start = _require_date(
                record.get(start_field),
                f"{start_field} at record {index}",
            )
            end = _require_date(
                record.get(end_field),
                f"{end_field} at record {index}",
            )

            if end <= start:
                raise ValueError(
                    f"Invalid half-open range at record {index}: "
                    f"{start_field} must be earlier than {end_field}."
                )

    return True
