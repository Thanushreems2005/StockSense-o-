
import pytest

from src.loader_validation import (
    normalize_text_value,
    normalize_store_code,
    normalize_store_records,
    validate_store_codes,
    apply_store_name_fallback,
    validate_city_names,
    validate_run_manifest,
    validate_clustering_definitions,
    validate_membership_date_coverage,
    validate_clustering_version_immutability,
    validate_store_memberships,
    find_overlapping_status_events,
    validate_status_events_against_store_closure,
    find_stale_open_status_events,
    report_weak_status_event_evidence,
    convert_inclusive_season_end_dates,
    validate_comparable_season_chains,
    validate_category_hierarchy,
    find_recipes_on_non_leaf_categories,
    validate_recipe_attribute_hashes,
    find_forbidden_recipe_attribute_keys,
    validate_recipe_attribute_keys,
    normalize_sku_variants,
    find_sku_variant_collisions,
    validate_sku_codes,
    validate_half_open_date_ranges,
)


# ---------------------------------------------------------
# L-01: General text normalization and fake-null counting
# ---------------------------------------------------------

def test_removes_edge_whitespace():
    assert normalize_text_value("  Mysuru  ") == "Mysuru"


def test_collapses_repeated_internal_spaces():
    assert normalize_text_value("Mysuru   Central") == "Mysuru Central"


@pytest.mark.parametrize("value", ["NA", "na", "null", "NULL", "-", "?", "-1", "9999"])
def test_fake_null_values_become_none(value):
    assert normalize_text_value(value) is None


def test_fake_null_with_whitespace_becomes_none():
    assert normalize_text_value("  NA  ") is None


def test_preserves_valid_text():
    assert normalize_text_value("Mysuru Central") == "Mysuru Central"


def test_preserves_existing_none():
    assert normalize_text_value(None) is None


def test_does_not_modify_original_string():
    original = "  Mysuru   Central  "
    normalize_text_value(original)
    assert original == "  Mysuru   Central  "


def test_normalize_store_records_counts_fake_nulls_per_column():
    records = [
        {"store_name": "NA", "city": "Mysuru"},
        {"store_name": "Central Store", "city": "?"},
        {"store_name": None, "city": "Bengaluru"},
    ]

    normalized, counts = normalize_store_records(
        records,
        columns=["store_name", "city"],
    )

    assert normalized == [
        {"store_name": None, "city": "Mysuru"},
        {"store_name": "Central Store", "city": None},
        {"store_name": None, "city": "Bengaluru"},
    ]
    assert counts == {"store_name": 1, "city": 1}
    assert records[0]["store_name"] == "NA"


# ---------------------------------------------------------
# L-02: Missing and duplicate store codes
# ---------------------------------------------------------

def test_reports_missing_store_codes():
    records = [
        {"store_id": 1, "store_code": "ST001"},
        {"store_id": 2, "store_code": None},
    ]

    report = validate_store_codes(records)

    assert report["missing"] == [2]


def test_reports_duplicate_store_codes():
    records = [
        {"store_id": 1, "store_code": "ST001"},
        {"store_id": 2, "store_code": "ST001"},
    ]

    report = validate_store_codes(records)

    assert report["duplicates"] == [["ST001", "ST001"]]


def test_reports_codes_differing_only_by_case_or_spaces():
    records = [
        {"store_id": 1, "store_code": "ST001"},
        {"store_id": 2, "store_code": " st001 "},
    ]

    report = validate_store_codes(records)

    assert report["normalized_collisions"] == [["ST001", " st001 "]]


def test_valid_store_codes_produce_empty_report():
    records = [
        {"store_id": 1, "store_code": "ST001"},
        {"store_id": 2, "store_code": "ST002"},
    ]

    report = validate_store_codes(records)

    assert report == {
        "missing": [],
        "duplicates": [],
        "normalized_collisions": [],
    }


# ---------------------------------------------------------
# L-03: Store code normalization
# ---------------------------------------------------------

def test_normalizes_store_code():
    assert normalize_store_code("  st001  ") == "ST001"


def test_normalizes_store_records():
    records = [{"store_id": 1, "store_code": " st001 "}]

    normalized = normalize_store_records(
        records,
        columns=["store_code"],
        normalize_store_codes=True,
    )

    assert normalized[0][0]["store_code"] == "ST001"


# ---------------------------------------------------------
# L-04: Store name fallback
# ---------------------------------------------------------

def test_missing_store_name_falls_back_to_store_code():
    records = [{"store_id": 1, "store_code": "ST001", "store_name": None}]

    normalized, fallback_log = apply_store_name_fallback(records)

    assert normalized[0]["store_name"] == "ST001"
    assert fallback_log == [{"store_id": 1, "store_code": "ST001"}]


def test_existing_store_name_is_preserved():
    records = [{"store_id": 1, "store_code": "ST001", "store_name": "Central"}]

    normalized, fallback_log = apply_store_name_fallback(records)

    assert normalized[0]["store_name"] == "Central"
    assert fallback_log == []


# ---------------------------------------------------------
# L-05: City spelling variants
# ---------------------------------------------------------

def test_reports_city_not_in_reference_list():
    records = [{"store_id": 1, "city": "Mysore"}]

    report = validate_city_names(records, reference_cities={"Mysuru", "Bengaluru"})

    assert report == [{"store_id": 1, "city": "Mysore"}]


def test_accepts_city_in_reference_list():
    records = [{"store_id": 1, "city": "Mysuru"}]

    report = validate_city_names(records, reference_cities={"Mysuru", "Bengaluru"})

    assert report == []


# ---------------------------------------------------------
# L-06: Clustering definition consistency
# ---------------------------------------------------------

def test_rejects_inconsistent_clustering_definition():
    records = [
        {
            "clustering_version": "v1",
            "definition_ref": "ref-a",
            "definition_hash": "hash-a",
        },
        {
            "clustering_version": "v1",
            "definition_ref": "ref-b",
            "definition_hash": "hash-a",
        },
    ]

    with pytest.raises(ValueError):
        validate_clustering_definitions(records)


def test_accepts_consistent_clustering_definition():
    records = [
        {
            "clustering_version": "v1",
            "definition_ref": "ref-a",
            "definition_hash": "hash-a",
        },
        {
            "clustering_version": "v1",
            "definition_ref": "ref-a",
            "definition_hash": "hash-a",
        },
    ]

    assert validate_clustering_definitions(records) is True


# ---------------------------------------------------------
# L-07: Clustering version immutability
# ---------------------------------------------------------

def test_rejects_change_to_version_already_used_by_run():
    with pytest.raises(ValueError):
        validate_clustering_version_immutability(
            version="v1",
            existing_definition_hash="hash-a",
            incoming_definition_hash="hash-b",
            used_versions={"v1"},
        )


def test_allows_new_unused_clustering_version():
    assert validate_clustering_version_immutability(
        version="v2",
        existing_definition_hash=None,
        incoming_definition_hash="hash-b",
        used_versions={"v1"},
    ) is True


def test_rejects_definition_ref_change_to_used_version():
    with pytest.raises(ValueError):
        validate_clustering_version_immutability(
            version="v1",
            existing_definition_hash="hash-a",
            incoming_definition_hash="hash-a",
            used_versions={"v1"},
            existing_definition_ref="ref-a",
            incoming_definition_ref="ref-b",
        )


def test_accepts_unchanged_definition_for_used_version():
    assert validate_clustering_version_immutability(
        version="v1",
        existing_definition_hash="hash-a",
        incoming_definition_hash="hash-a",
        used_versions={"v1"},
        existing_definition_ref="ref-a",
        incoming_definition_ref="ref-a",
    ) is True


def test_accepts_valid_run_manifest():
    manifest = {
        "run_id": "RUN001",
        "clustering_version": "v1",
        "definition_hash": "hash-a",
    }

    assert validate_run_manifest(
        manifest,
        expected_clustering_version="v1",
        expected_definition_hash="hash-a",
    ) is True


def test_rejects_manifest_with_missing_clustering_version():
    manifest = {
        "run_id": "RUN001",
        "definition_hash": "hash-a",
    }

    with pytest.raises(ValueError):
        validate_run_manifest(
            manifest,
            expected_clustering_version="v1",
            expected_definition_hash="hash-a",
        )


def test_rejects_manifest_with_missing_definition_hash():
    manifest = {
        "run_id": "RUN001",
        "clustering_version": "v1",
    }

    with pytest.raises(ValueError):
        validate_run_manifest(
            manifest,
            expected_clustering_version="v1",
            expected_definition_hash="hash-a",
        )


def test_rejects_manifest_with_wrong_clustering_version():
    manifest = {
        "run_id": "RUN001",
        "clustering_version": "v2",
        "definition_hash": "hash-a",
    }

    with pytest.raises(ValueError):
        validate_run_manifest(
            manifest,
            expected_clustering_version="v1",
            expected_definition_hash="hash-a",
        )


def test_rejects_manifest_with_wrong_definition_hash():
    manifest = {
        "run_id": "RUN001",
        "clustering_version": "v1",
        "definition_hash": "hash-b",
    }

    with pytest.raises(ValueError):
        validate_run_manifest(
            manifest,
            expected_clustering_version="v1",
            expected_definition_hash="hash-a",
        )

# ---------------------------------------------------------
# L-08: Store membership coverage
# ---------------------------------------------------------

def test_reports_missing_store_memberships():
    required_stores = {1, 2, 3}
    memberships = [
        {"store_id": 1, "clustering_version": "v1"},
        {"store_id": 2, "clustering_version": "v1"},
    ]

    missing = validate_store_memberships(
        required_stores=required_stores,
        memberships=memberships,
        clustering_version="v1",
    )

    assert missing == [3]


def test_accepts_complete_store_memberships():
    required_stores = {1, 2}
    memberships = [
        {"store_id": 1, "clustering_version": "v1"},
        {"store_id": 2, "clustering_version": "v1"},
    ]

    missing = validate_store_memberships(
        required_stores=required_stores,
        memberships=memberships,
        clustering_version="v1",
    )

    assert missing == []


def test_accepts_membership_covering_entire_run_period():
    memberships = [
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-01-01",
            "end_date": "2026-06-01",
        }
    ]

    assert validate_membership_date_coverage(
        store_id=101,
        memberships=memberships,
        clustering_version="v1",
        run_start_date="2026-02-01",
        run_end_date="2026-05-01",
    ) is True


def test_rejects_membership_starting_after_run_start():
    memberships = [
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-03-01",
            "end_date": "2026-06-01",
        }
    ]

    with pytest.raises(ValueError):
        validate_membership_date_coverage(
            store_id=101,
            memberships=memberships,
            clustering_version="v1",
            run_start_date="2026-02-01",
            run_end_date="2026-05-01",
        )


def test_rejects_membership_ending_before_run_end():
    memberships = [
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-01-01",
            "end_date": "2026-04-01",
        }
    ]

    with pytest.raises(ValueError):
        validate_membership_date_coverage(
            store_id=101,
            memberships=memberships,
            clustering_version="v1",
            run_start_date="2026-02-01",
            run_end_date="2026-05-01",
        )


def test_rejects_gap_between_membership_periods():
    memberships = [
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-01-01",
            "end_date": "2026-03-01",
        },
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-03-15",
            "end_date": "2026-06-01",
        },
    ]

    with pytest.raises(ValueError):
        validate_membership_date_coverage(
            store_id=101,
            memberships=memberships,
            clustering_version="v1",
            run_start_date="2026-02-01",
            run_end_date="2026-05-01",
        )


def test_accepts_adjacent_membership_periods_without_gap():
    memberships = [
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-01-01",
            "end_date": "2026-03-01",
        },
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-03-01",
            "end_date": "2026-06-01",
        },
    ]

    assert validate_membership_date_coverage(
        store_id=101,
        memberships=memberships,
        clustering_version="v1",
        run_start_date="2026-02-01",
        run_end_date="2026-05-01",
    ) is True


# Proves an open-ended membership starting before the run covers the run.
def test_accepts_open_ended_membership_covering_run():
    memberships = [
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-01-01",
            "end_date": None,
        }
    ]

    assert validate_membership_date_coverage(
        store_id=101,
        memberships=memberships,
        clustering_version="v1",
        run_start_date="2026-02-01",
        run_end_date="2026-05-01",
    ) is True


# Proves an open-ended membership starting on the run start covers the run.
def test_accepts_open_ended_membership_starting_on_run_start():
    memberships = [
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-02-01",
            "end_date": None,
        }
    ]

    assert validate_membership_date_coverage(
        store_id=101,
        memberships=memberships,
        clustering_version="v1",
        run_start_date="2026-02-01",
        run_end_date="2026-05-01",
    ) is True


# Proves a closed period can be followed by an adjacent open-ended period.
def test_accepts_closed_then_open_ended_adjacent_memberships():
    memberships = [
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-01-01",
            "end_date": "2026-03-01",
        },
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-03-01",
            "end_date": None,
        },
    ]

    assert validate_membership_date_coverage(
        store_id=101,
        memberships=memberships,
        clustering_version="v1",
        run_start_date="2026-02-01",
        run_end_date="2026-05-01",
    ) is True


# Proves an open-ended membership starting after the run starts leaves a gap.
def test_rejects_open_ended_membership_starting_after_run_start():
    memberships = [
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-03-01",
            "end_date": None,
        }
    ]

    with pytest.raises(ValueError, match="coverage gap"):
        validate_membership_date_coverage(
            store_id=101,
            memberships=memberships,
            clustering_version="v1",
            run_start_date="2026-02-01",
            run_end_date="2026-05-01",
        )


# Proves an open-ended membership starting on the run end does not cover it.
def test_rejects_open_ended_membership_starting_on_run_end():
    memberships = [
        {
            "store_id": 101,
            "clustering_version": "v1",
            "start_date": "2026-05-01",
            "end_date": None,
        }
    ]

    with pytest.raises(ValueError, match="no membership covering"):
        validate_membership_date_coverage(
            store_id=101,
            memberships=memberships,
            clustering_version="v1",
            run_start_date="2026-02-01",
            run_end_date="2026-05-01",
        )


# ---------------------------------------------------------
# L-09: Overlapping status-history events
# ---------------------------------------------------------

def test_flags_overlapping_status_events():
    records = [
        {
            "store_id": 1,
            "event_type": "CLOSURE",
            "start_date": "2026-01-01",
            "end_date": "2026-02-01",
        },
        {
            "store_id": 1,
            "event_type": "CLOSURE",
            "start_date": "2026-01-15",
            "end_date": "2026-02-15",
        },
    ]

    overlaps = find_overlapping_status_events(records)

    assert len(overlaps) == 1


def test_does_not_flag_adjacent_status_events():
    records = [
        {
            "store_id": 1,
            "event_type": "CLOSURE",
            "start_date": "2026-01-01",
            "end_date": "2026-02-01",
        },
        {
            "store_id": 1,
            "event_type": "CLOSURE",
            "start_date": "2026-02-01",
            "end_date": "2026-03-01",
        },
    ]

    assert find_overlapping_status_events(records) == []


# ---------------- L-09: Additional edge cases ----------------

def test_flags_exact_duplicate_status_events():
    events = [
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-01-01",
            "end_date": "2026-02-01",
        },
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-01-01",
            "end_date": "2026-02-01",
        },
    ]

    result = find_overlapping_status_events(events)

    assert len(result) == 1


def test_flags_fully_contained_status_event():
    events = [
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-01-01",
            "end_date": "2026-04-01",
        },
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-02-01",
            "end_date": "2026-03-01",
        },
    ]

    result = find_overlapping_status_events(events)

    assert len(result) == 1


def test_flags_open_ended_status_event_overlap():
    events = [
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-01-01",
            "end_date": None,
        },
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-02-01",
            "end_date": "2026-03-01",
        },
    ]

    result = find_overlapping_status_events(events)

    assert len(result) == 1


def test_does_not_flag_events_for_different_stores():
    events = [
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-01-01",
            "end_date": "2026-03-01",
        },
        {
            "store_id": 102,
            "event_type": "CLOSURE",
            "start_date": "2026-02-01",
            "end_date": "2026-04-01",
        },
    ]

    result = find_overlapping_status_events(events)

    assert result == []


def test_does_not_flag_events_for_different_event_types():
    events = [
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-01-01",
            "end_date": "2026-03-01",
        },
        {
            "store_id": 101,
            "event_type": "RENOVATION",
            "start_date": "2026-02-01",
            "end_date": "2026-04-01",
        },
    ]

    result = find_overlapping_status_events(events)

    assert result == []

# ---------------------------------------------------------
# L-10: Status events after store closure
# ---------------------------------------------------------

def test_rejects_status_event_starting_after_store_closure():
    events = [
        {
            "store_id": 1,
            "start_date": "2026-03-01",
        }
    ]
    stores = [{"store_id": 1, "closed_on": "2026-02-01"}]

    with pytest.raises(ValueError):
        validate_status_events_against_store_closure(events, stores)


def test_accepts_status_event_starting_before_store_closure():
    events = [
        {
            "store_id": 1,
            "start_date": "2026-01-01",
        }
    ]
    stores = [{"store_id": 1, "closed_on": "2026-02-01"}]

    assert validate_status_events_against_store_closure(events, stores) is True


# =========================================================
# L-10: Additional boundary and multiple-event cases
# =========================================================

def test_accepts_status_event_starting_on_store_closure_date():
    events = [{"store_id": 1, "start_date": "2026-10-15"}]
    stores = [{"store_id": 1, "closed_on": "2026-10-15"}]

    assert validate_status_events_against_store_closure(events, stores) is True


def test_accepts_status_event_when_store_has_no_closure_date():
    events = [{"store_id": 1, "start_date": "2026-10-20"}]
    stores = [{"store_id": 1, "closed_on": None}]

    assert validate_status_events_against_store_closure(events, stores) is True


def test_rejects_multiple_events_if_one_starts_after_store_closure():
    events = [
        {"store_id": 1, "start_date": "2026-10-10"},
        {"store_id": 1, "start_date": "2026-10-20"},
    ]
    stores = [{"store_id": 1, "closed_on": "2026-10-15"}]

    with pytest.raises(ValueError, match="Status events start after store closure"):
        validate_status_events_against_store_closure(events, stores)


# =========================================================
# L-11: Stale open status-history events (flag only)
# =========================================================

def test_flags_open_event_older_than_30_days():
    events = [
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-01-01",
            "end_date": None,
        }
    ]

    result = find_stale_open_status_events(
        events,
        reference_date="2026-02-15",
    )

    assert len(result) == 1


def test_does_not_flag_open_event_exactly_30_days_old():
    events = [
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-01-16",
            "end_date": None,
        }
    ]

    result = find_stale_open_status_events(
        events,
        reference_date="2026-02-15",
    )

    assert result == []


def test_does_not_flag_recent_open_event():
    events = [
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-02-01",
            "end_date": None,
        }
    ]

    result = find_stale_open_status_events(
        events,
        reference_date="2026-02-15",
    )

    assert result == []


def test_does_not_flag_closed_status_event():
    events = [
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-01-01",
            "end_date": "2026-01-20",
        }
    ]

    result = find_stale_open_status_events(
        events,
        reference_date="2026-02-15",
    )

    assert result == []


def test_stale_event_check_does_not_modify_original_records():
    events = [
        {
            "store_id": 101,
            "event_type": "CLOSURE",
            "start_date": "2026-01-01",
            "end_date": None,
        }
    ]

    original_events = [record.copy() for record in events]

    find_stale_open_status_events(
        events,
        reference_date="2026-02-15",
    )

    assert events == original_events

# =========================================================
# L-12: Evidence for demand-changing status events
# =========================================================

def test_reports_demand_change_event_with_no_evidence():
    events = [
        {
            "store_id": 1,
            "demand_action": "EXCLUDE",
            "evidence_ref": None,
            "evidence_note": "",
        }
    ]

    report = report_weak_status_event_evidence(
        events,
        evidence_fields=("evidence_ref", "evidence_note"),
    )

    assert len(report) == 1
    assert report[0]["missing_evidence_fields"] == [
        "evidence_ref",
        "evidence_note",
    ]


def test_reports_partially_populated_demand_change_evidence():
    events = [
        {
            "store_id": 1,
            "demand_action": "ADJUST",
            "evidence_ref": "DOC-001",
            "evidence_note": None,
        }
    ]

    report = report_weak_status_event_evidence(
        events,
        evidence_fields=("evidence_ref", "evidence_note"),
    )

    assert len(report) == 1
    assert report[0]["missing_evidence_fields"] == ["evidence_note"]


def test_accepts_demand_change_event_with_all_configured_evidence():
    events = [
        {
            "store_id": 1,
            "demand_action": "EXCLUDE",
            "evidence_ref": "DOC-001",
            "evidence_note": "Verified store closure",
        }
    ]

    assert report_weak_status_event_evidence(
        events,
        evidence_fields=("evidence_ref", "evidence_note"),
    ) == []


def test_does_not_require_evidence_for_other_actions():
    events = [
        {
            "store_id": 1,
            "demand_action": "FLAG",
            "evidence_ref": None,
            "evidence_note": None,
        }
    ]

    assert report_weak_status_event_evidence(
        events,
        evidence_fields=("evidence_ref", "evidence_note"),
    ) == []


def test_l12_requires_configured_evidence_fields():
    with pytest.raises(ValueError):
        report_weak_status_event_evidence(
            [{"demand_action": "EXCLUDE"}],
            evidence_fields=(),
        )


# =========================================================
# L-13: Inclusive source end-date conversion
# =========================================================

def test_converts_inclusive_season_end_to_exclusive():
    seasons = [
        {
            "season_id": 1,
            "start_date": "2026-01-01",
            "end_date": "2026-03-31",
        }
    ]

    converted, log = convert_inclusive_season_end_dates(seasons)

    assert converted[0]["end_date"].isoformat() == "2026-04-01"
    assert log[0]["inclusive_end_date"].isoformat() == "2026-03-31"
    assert log[0]["exclusive_end_date"].isoformat() == "2026-04-01"


def test_l13_does_not_modify_source_season_records():
    seasons = [{"season_id": 1, "end_date": "2026-03-31"}]

    convert_inclusive_season_end_dates(seasons)

    assert seasons[0]["end_date"] == "2026-03-31"


def test_l13_handles_year_end_boundary():
    seasons = [{"season_id": 1, "end_date": "2026-12-31"}]

    converted, _ = convert_inclusive_season_end_dates(seasons)

    assert converted[0]["end_date"].isoformat() == "2027-01-01"


def test_l13_rejects_missing_source_end_date():
    with pytest.raises(ValueError):
        convert_inclusive_season_end_dates(
            [{"season_id": 1, "end_date": None}]
        )


# =========================================================
# L-14: Comparable-season references and cycles
# =========================================================

def test_accepts_valid_comparable_season_chain():
    seasons = [
        {"season_id": 1, "comparable_season_id": 2},
        {"season_id": 2, "comparable_season_id": 3},
        {"season_id": 3, "comparable_season_id": None},
    ]

    assert validate_comparable_season_chains(seasons) is True


def test_accepts_seasons_without_comparable_targets():
    seasons = [
        {"season_id": 1, "comparable_season_id": None},
        {"season_id": 2, "comparable_season_id": None},
    ]

    assert validate_comparable_season_chains(seasons) is True


def test_rejects_missing_comparable_season_target():
    seasons = [
        {"season_id": 1, "comparable_season_id": 99},
    ]

    with pytest.raises(ValueError, match="missing comparable season"):
        validate_comparable_season_chains(seasons)


def test_rejects_two_season_comparable_cycle():
    seasons = [
        {"season_id": 1, "comparable_season_id": 2},
        {"season_id": 2, "comparable_season_id": 1},
    ]

    with pytest.raises(ValueError, match="cycle"):
        validate_comparable_season_chains(seasons)


def test_rejects_self_referencing_comparable_season():
    seasons = [
        {"season_id": 1, "comparable_season_id": 1},
    ]

    with pytest.raises(ValueError, match="cycle"):
        validate_comparable_season_chains(seasons)


def test_rejects_duplicate_season_ids():
    seasons = [
        {"season_id": 1, "comparable_season_id": None},
        {"season_id": 1, "comparable_season_id": None},
    ]

    with pytest.raises(ValueError, match="Duplicate season_id"):
        validate_comparable_season_chains(seasons)


# =========================================================
# L-15: Category hierarchy depth
# =========================================================

def test_accepts_two_level_category_hierarchy():
    categories = [
        {"category_id": 1, "parent_category_id": None},
        {"category_id": 2, "parent_category_id": 1},
    ]

    assert validate_category_hierarchy(categories) is True


def test_accepts_multiple_independent_root_categories():
    categories = [
        {"category_id": 1, "parent_category_id": None},
        {"category_id": 2, "parent_category_id": None},
        {"category_id": 3, "parent_category_id": 2},
    ]

    assert validate_category_hierarchy(categories) is True


def test_rejects_category_hierarchy_deeper_than_two_levels():
    categories = [
        {"category_id": 1, "parent_category_id": None},
        {"category_id": 2, "parent_category_id": 1},
        {"category_id": 3, "parent_category_id": 2},
    ]

    with pytest.raises(ValueError, match="maximum allowed"):
        validate_category_hierarchy(categories)


def test_rejects_category_with_missing_parent():
    categories = [
        {"category_id": 1, "parent_category_id": 99},
    ]

    with pytest.raises(ValueError, match="missing parent"):
        validate_category_hierarchy(categories)


def test_rejects_category_hierarchy_cycle():
    categories = [
        {"category_id": 1, "parent_category_id": 2},
        {"category_id": 2, "parent_category_id": 1},
    ]

    with pytest.raises(ValueError, match="cycle"):
        validate_category_hierarchy(categories)


def test_rejects_duplicate_category_ids():
    categories = [
        {"category_id": 1, "parent_category_id": None},
        {"category_id": 1, "parent_category_id": None},
    ]

    with pytest.raises(ValueError, match="Duplicate category_id"):
        validate_category_hierarchy(categories)


# =========================================================
# L-16: Recipes assigned to leaf categories
# =========================================================

def test_flags_recipe_assigned_to_non_leaf_category():
    categories = [
        {"category_id": 1, "parent_category_id": None},
        {"category_id": 2, "parent_category_id": 1},
    ]
    recipes = [{"recipe_id": 10, "category_id": 1}]

    report = find_recipes_on_non_leaf_categories(recipes, categories)

    assert report == [{
        "index": 0,
        "recipe_id": 10,
        "category_id": 1,
        "issue": "non_leaf_category",
    }]


def test_accepts_recipe_assigned_to_leaf_category():
    categories = [
        {"category_id": 1, "parent_category_id": None},
        {"category_id": 2, "parent_category_id": 1},
    ]
    recipes = [{"recipe_id": 10, "category_id": 2}]

    assert find_recipes_on_non_leaf_categories(recipes, categories) == []


def test_flags_recipe_with_missing_category():
    recipes = [{"recipe_id": 10, "category_id": 99}]
    categories = [{"category_id": 1, "parent_category_id": None}]

    report = find_recipes_on_non_leaf_categories(recipes, categories)

    assert report[0]["issue"] == "missing_category"


def test_l16_does_not_modify_recipe_records():
    categories = [
        {"category_id": 1, "parent_category_id": None},
        {"category_id": 2, "parent_category_id": 1},
    ]
    recipes = [{"recipe_id": 10, "category_id": 1}]
    original = [record.copy() for record in recipes]

    find_recipes_on_non_leaf_categories(recipes, categories)

    assert recipes == original


# =========================================================
# L-17: Recipe attribute hash verification
# =========================================================

def test_accepts_recipe_with_correct_hash_and_version():
    from src.recipe_hash import HASH_VERSION, generate_recipe_hash

    attributes = {"fabric": "cotton"}
    recipes = [{
        "recipe_id": 1,
        "category_id": 10,
        "attributes": attributes,
        "attribute_hash": generate_recipe_hash(10, attributes),
        "hash_version": HASH_VERSION,
    }]

    assert validate_recipe_attribute_hashes(recipes) is True


def test_rejects_recipe_with_incorrect_attribute_hash():
    recipes = [{
        "recipe_id": 1,
        "category_id": 10,
        "attributes": {"fabric": "cotton"},
        "attribute_hash": "0" * 64,
        "hash_version": 1,
    }]

    with pytest.raises(ValueError, match="attribute_hash mismatch"):
        validate_recipe_attribute_hashes(recipes)


def test_rejects_recipe_with_wrong_hash_version():
    recipes = [{
        "recipe_id": 1,
        "category_id": 10,
        "attributes": {"fabric": "cotton"},
        "attribute_hash": "0" * 64,
        "hash_version": 999,
    }]

    with pytest.raises(ValueError, match="hash_version"):
        validate_recipe_attribute_hashes(recipes)


def test_rejects_recipe_with_missing_hash():
    recipes = [{
        "recipe_id": 1,
        "category_id": 10,
        "attributes": {"fabric": "cotton"},
        "attribute_hash": None,
        "hash_version": 1,
    }]

    with pytest.raises(ValueError, match="missing attribute hash"):
        validate_recipe_attribute_hashes(recipes)


def test_l17_does_not_modify_recipe_records():
    from src.recipe_hash import HASH_VERSION, generate_recipe_hash

    attributes = {"fabric": "cotton"}
    recipes = [{
        "recipe_id": 1,
        "category_id": 10,
        "attributes": attributes,
        "attribute_hash": generate_recipe_hash(10, attributes),
        "hash_version": HASH_VERSION,
    }]
    original = [record.copy() for record in recipes]

    validate_recipe_attribute_hashes(recipes)

    assert recipes == original


# =========================================================
# L-18: Forbidden colour/size recipe attribute keys
# =========================================================

@pytest.mark.parametrize("forbidden_key", ["colour", "color", "size", "Colour", " SIZE "])
def test_flags_forbidden_recipe_attribute_key(forbidden_key):
    recipes = [{
        "recipe_id": 1,
        "attributes": {forbidden_key: "blue"},
    }]

    report = find_forbidden_recipe_attribute_keys(recipes)

    assert len(report) == 1


def test_flags_forbidden_key_inside_nested_object():
    recipes = [{
        "recipe_id": 1,
        "attributes": {
            "details": {
                "size": "L",
            }
        },
    }]

    assert find_forbidden_recipe_attribute_keys(recipes)


def test_flags_forbidden_key_inside_array_of_objects():
    recipes = [{
        "recipe_id": 1,
        "attributes": {
            "materials": [
                {"fabric": "cotton"},
                {"colour": "blue"},
            ]
        },
    }]

    assert find_forbidden_recipe_attribute_keys(recipes)


def test_accepts_recipe_attributes_without_forbidden_keys():
    recipes = [{
        "recipe_id": 1,
        "attributes": {
            "fabric": "cotton",
            "fit": "regular",
        },
    }]

    assert validate_recipe_attribute_keys(recipes) is True


def test_rejects_forbidden_recipe_attribute_keys():
    recipes = [{
        "recipe_id": 1,
        "attributes": {"size": "L"},
    }]

    with pytest.raises(ValueError, match="Forbidden recipe attribute keys"):
        validate_recipe_attribute_keys(recipes)


# =========================================================
# L-19: SKU colour/size normalization and collisions
# =========================================================

def test_normalizes_sku_colour_and_trims_size():
    skus = [{
        "sku_id": 1,
        "recipe_id": 10,
        "colour": "  BLUE ",
        "size": " L ",
    }]

    normalized = normalize_sku_variants(skus)

    assert normalized[0]["colour"] == "blue"
    assert normalized[0]["size"] == "L"


def test_reports_sku_collision_after_colour_normalization():
    skus = [
        {
            "sku_id": 1,
            "recipe_id": 10,
            "colour": "Blue",
            "size": "L",
        },
        {
            "sku_id": 2,
            "recipe_id": 10,
            "colour": " blue ",
            "size": "L",
        },
    ]

    report = find_sku_variant_collisions(skus)

    assert len(report) == 1
    assert report[0]["sku_identifiers"] == [1, 2]


def test_reports_sku_collision_after_size_whitespace_normalization():
    skus = [
        {"sku_id": 1, "recipe_id": 10, "colour": "blue", "size": " L"},
        {"sku_id": 2, "recipe_id": 10, "colour": "blue", "size": "L "},
    ]

    assert len(find_sku_variant_collisions(skus)) == 1


def test_does_not_report_different_recipe_as_sku_collision():
    skus = [
        {"sku_id": 1, "recipe_id": 10, "colour": "blue", "size": "L"},
        {"sku_id": 2, "recipe_id": 11, "colour": "blue", "size": "L"},
    ]

    assert find_sku_variant_collisions(skus) == []


def test_does_not_report_different_size_as_sku_collision():
    skus = [
        {"sku_id": 1, "recipe_id": 10, "colour": "blue", "size": "L"},
        {"sku_id": 2, "recipe_id": 10, "colour": "blue", "size": "M"},
    ]

    assert find_sku_variant_collisions(skus) == []


def test_l19_does_not_modify_original_skus():
    skus = [
        {"sku_id": 1, "recipe_id": 10, "colour": " BLUE ", "size": " L "}
    ]
    original = [record.copy() for record in skus]

    normalize_sku_variants(skus)

    assert skus == original


def test_normalizes_blank_sku_colour_and_size_to_none():
    skus = [{"sku_id": 1, "colour": "  ", "size": ""}]

    normalized = normalize_sku_variants(skus)

    assert normalized[0]["colour"] is None
    assert normalized[0]["size"] is None


# =========================================================
# L-20: Missing and duplicate SKU codes
# =========================================================

def test_reports_missing_sku_codes():
    skus = [
        {"sku_id": 1, "sku_code": "SKU001"},
        {"sku_id": 2, "sku_code": None},
    ]

    assert validate_sku_codes(skus)["missing"] == [2]


def test_reports_duplicate_sku_codes():
    skus = [
        {"sku_id": 1, "sku_code": "SKU001"},
        {"sku_id": 2, "sku_code": "SKU001"},
    ]

    assert validate_sku_codes(skus)["duplicates"] == [
        ["SKU001", "SKU001"]
    ]


def test_accepts_unique_non_missing_sku_codes():
    skus = [
        {"sku_id": 1, "sku_code": "SKU001"},
        {"sku_id": 2, "sku_code": "SKU002"},
    ]

    assert validate_sku_codes(skus) == {
        "missing": [],
        "duplicates": [],
    }


def test_reports_blank_sku_code_as_missing():
    skus = [{"sku_id": 1, "sku_code": "   "}]

    assert validate_sku_codes(skus)["missing"] == [1]


# =========================================================
# L-21: Half-open date-range consistency
# =========================================================

def test_accepts_valid_half_open_date_range():
    records = [{
        "start_date": "2026-01-01",
        "end_date": "2026-02-01",
    }]

    assert validate_half_open_date_ranges(
        records,
        range_fields=(("start_date", "end_date"),),
    ) is True


def test_rejects_half_open_range_with_equal_dates():
    records = [{
        "start_date": "2026-01-01",
        "end_date": "2026-01-01",
    }]

    with pytest.raises(ValueError, match="Invalid half-open range"):
        validate_half_open_date_ranges(
            records,
            range_fields=(("start_date", "end_date"),),
        )


def test_rejects_half_open_range_with_end_before_start():
    records = [{
        "start_date": "2026-02-01",
        "end_date": "2026-01-01",
    }]

    with pytest.raises(ValueError, match="Invalid half-open range"):
        validate_half_open_date_ranges(
            records,
            range_fields=(("start_date", "end_date"),),
        )


def test_rejects_missing_half_open_range_endpoint():
    records = [{
        "start_date": "2026-01-01",
        "end_date": None,
    }]

    with pytest.raises(ValueError):
        validate_half_open_date_ranges(
            records,
            range_fields=(("start_date", "end_date"),),
        )


def test_accepts_adjacent_half_open_ranges():
    records = [
        {"start_date": "2026-01-01", "end_date": "2026-02-01"},
        {"start_date": "2026-02-01", "end_date": "2026-03-01"},
    ]

    assert validate_half_open_date_ranges(
        records,
        range_fields=(("start_date", "end_date"),),
    ) is True


def test_l21_validates_multiple_date_range_pairs():
    records = [{
        "start_date": "2026-01-01",
        "end_date": "2026-02-01",
        "active_from": "2026-01-15",
        "active_until": "2026-01-30",
    }]

    assert validate_half_open_date_ranges(
        records,
        range_fields=(
            ("start_date", "end_date"),
            ("active_from", "active_until"),
        ),
    ) is True


def test_l21_requires_at_least_one_range_pair():
    with pytest.raises(ValueError):
        validate_half_open_date_ranges([], range_fields=())
