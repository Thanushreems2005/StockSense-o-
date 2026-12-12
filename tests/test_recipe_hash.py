
"""
Tests for StockSense O recipe-hash canonicalization.

Contract version: 1
Hash algorithm: SHA-256

These tests verify:
1. Deterministic recipe identity.
2. String and object normalization.
3. Ordered and unordered array behaviour.
4. Nested structures.
5. Numeric and Boolean data types.
6. Input validation.
7. SHA-256 output format.
8. Rejection of unsupported Python data structures.
"""

import re

import pytest

from src.recipe_hash import generate_recipe_hash


# =========================================================
# Helper function
# =========================================================

# Keeps individual tests readable.
# ordered_attributes identifies arrays whose order must be preserved.
def recipe_hash(category_id, attributes, ordered_attributes=()):
    return generate_recipe_hash(
        category_id=category_id,
        attributes=attributes,
        ordered_attributes=ordered_attributes,
    )


# =========================================================
# 1. Object key ordering
# =========================================================

# Dictionary key order must not affect the recipe hash.
def test_different_object_key_order_produces_same_hash():
    first = {"fabric": "cotton", "fit": "regular"}
    second = {"fit": "regular", "fabric": "cotton"}

    assert recipe_hash(1, first) == recipe_hash(1, second)


# =========================================================
# 2. Missing and null attributes
# =========================================================

# Missing attributes and null-valued attributes are equivalent.
def test_missing_and_null_attributes_produce_same_hash():
    first = {"fabric": "cotton"}
    second = {"fabric": "cotton", "pattern": None}

    assert recipe_hash(1, first) == recipe_hash(1, second)


# =========================================================
# 3. Recipe identity
# =========================================================

# Changing a meaningful attribute must change the hash.
def test_changing_an_attribute_changes_the_hash():
    first = {"fabric": "cotton"}
    second = {"fabric": "silk"}

    assert recipe_hash(1, first) != recipe_hash(1, second)


# Category ID is part of the recipe identity.
def test_different_categories_produce_different_hashes():
    attributes = {"fabric": "cotton"}

    assert recipe_hash(1, attributes) != recipe_hash(2, attributes)


# =========================================================
# 4. String normalization
# =========================================================

# Leading/trailing spaces and letter case must not affect the hash.
def test_strings_are_trimmed_and_lowercased():
    first = {"fabric": " Cotton "}
    second = {"fabric": "cotton"}

    assert recipe_hash(1, first) == recipe_hash(1, second)


# =========================================================
# 5. Unordered arrays
# =========================================================

# Default arrays behave like sets, so element order is irrelevant.
def test_unordered_array_order_does_not_change_hash():
    first = {"fabric": ["cotton", "linen"]}
    second = {"fabric": ["linen", "cotton"]}

    assert recipe_hash(1, first) == recipe_hash(1, second)


# Duplicate elements must be removed from unordered arrays.
def test_unordered_array_duplicates_are_removed():
    first = {"fabric": ["cotton", "linen", "cotton"]}
    second = {"fabric": ["cotton", "linen"]}

    assert recipe_hash(1, first) == recipe_hash(1, second)


# Null and empty-string elements must be removed from arrays.
def test_null_and_empty_strings_are_removed_from_arrays():
    first = {"fabric": ["cotton", None, "", "   ", "linen"]}
    second = {"fabric": ["cotton", "linen"]}

    assert recipe_hash(1, first) == recipe_hash(1, second)


# An array that becomes empty after normalization is omitted.
def test_array_that_becomes_empty_is_omitted():
    first = {"fabric": []}
    second = {"fabric": None}
    third = {}

    assert recipe_hash(1, first) == recipe_hash(1, second)
    assert recipe_hash(1, second) == recipe_hash(1, third)


# =========================================================
# 6. Explicitly ordered attributes
# =========================================================

# Declared ordered arrays must preserve their element order.
def test_ordered_attribute_preserves_array_order():
    first = {"fabric_sequence": ["cotton", "linen"]}
    second = {"fabric_sequence": ["linen", "cotton"]}

    ordered = {"fabric_sequence"}

    assert recipe_hash(1, first, ordered_attributes=ordered) != recipe_hash(
        1, second, ordered_attributes=ordered
    )


# Ordered arrays must preserve duplicate elements.
def test_ordered_attribute_preserves_duplicate_values():
    first = {"fabric_sequence": ["cotton", "linen", "cotton"]}
    second = {"fabric_sequence": ["cotton", "linen"]}

    ordered = {"fabric_sequence"}

    assert recipe_hash(1, first, ordered_attributes=ordered) != recipe_hash(
        1, second, ordered_attributes=ordered
    )


# Ordered attribute rules must also work inside nested objects.
def test_nested_ordered_attribute_preserves_array_order():
    first = {
        "details": {
            "fabric_sequence": ["cotton", "linen"]
        }
    }

    second = {
        "details": {
            "fabric_sequence": ["linen", "cotton"]
        }
    }

    ordered = {"fabric_sequence"}

    assert recipe_hash(1, first, ordered_attributes=ordered) != recipe_hash(
        1, second, ordered_attributes=ordered
    )


# =========================================================
# 7. Nested objects and arrays
# =========================================================

# Nested dictionary key order must not affect the hash.
def test_nested_object_key_order_does_not_change_hash():
    first = {"details": {"fabric": "cotton", "fit": "regular"}}
    second = {"details": {"fit": "regular", "fabric": "cotton"}}

    assert recipe_hash(1, first) == recipe_hash(1, second)


# Nested unordered arrays must follow the same set behaviour.
def test_nested_unordered_arrays_are_normalized():
    first = {"details": {"materials": ["cotton", "linen"]}}
    second = {"details": {"materials": ["linen", "cotton"]}}

    assert recipe_hash(1, first) == recipe_hash(1, second)


# =========================================================
# 8. Numeric and data-type consistency
# =========================================================

# Equivalent integer and float values must produce the same hash.
def test_integer_and_equivalent_float_produce_same_hash():
    first = {"weight": 1}
    second = {"weight": 1.0}

    assert recipe_hash(1, first) == recipe_hash(1, second)


# Numbers and numeric strings are different data types.
def test_number_and_numeric_string_produce_different_hashes():
    first = {"weight": 10}
    second = {"weight": "10"}

    assert recipe_hash(1, first) != recipe_hash(1, second)


# Boolean values must remain distinct from numbers.
def test_boolean_and_number_remain_different_types():
    first = {"feature": True}
    second = {"feature": 1}

    assert recipe_hash(1, first) != recipe_hash(1, second)


# =========================================================
# 9. Category ID validation
# =========================================================

# Category IDs must be integers, not strings or Boolean values.
@pytest.mark.parametrize(
    "invalid_category_id",
    ["1", 1.5, True, None],
)
def test_invalid_category_id_is_rejected(invalid_category_id):
    with pytest.raises(TypeError):
        recipe_hash(invalid_category_id, {"fabric": "cotton"})


# =========================================================
# 10. Attribute input validation
# =========================================================

# Recipe attributes must be supplied as a dictionary.
@pytest.mark.parametrize(
    "invalid_attributes",
    [
        ["cotton", "linen"],
        "cotton",
        None,
        123,
    ],
)
def test_non_dictionary_attributes_are_rejected(invalid_attributes):
    with pytest.raises(TypeError):
        recipe_hash(1, invalid_attributes)


# Attribute names must be strings.
def test_non_string_attribute_key_is_rejected():
    attributes = {123: "cotton"}

    with pytest.raises(TypeError):
        recipe_hash(1, attributes)


# =========================================================
# 11. Unsupported numeric values
# =========================================================

# NaN and positive/negative infinity are not valid JSON numbers.
@pytest.mark.parametrize(
    "invalid_number",
    [
        float("nan"),
        float("inf"),
        float("-inf"),
    ],
)
def test_non_finite_numbers_are_rejected(invalid_number):
    attributes = {"weight": invalid_number}

    with pytest.raises(ValueError):
        recipe_hash(1, attributes)


# =========================================================
# 12. Ordered attribute declaration validation
# =========================================================

# A string must not be accepted as the collection of ordered names.
def test_ordered_attributes_cannot_be_a_string():
    with pytest.raises(TypeError):
        recipe_hash(
            1,
            {"fabric_sequence": ["cotton", "linen"]},
            ordered_attributes="fabric_sequence",
        )


# Every declared ordered attribute name must be a string.
def test_non_string_ordered_attribute_name_is_rejected():
    with pytest.raises(TypeError):
        recipe_hash(
            1,
            {"fabric_sequence": ["cotton", "linen"]},
            ordered_attributes={123},
        )


# =========================================================
# 13. Hash output validation
# =========================================================

# SHA-256 output must contain exactly 64 lowercase hexadecimal characters.
def test_generated_hash_has_valid_sha256_format():
    result = recipe_hash(1, {"fabric": "cotton"})

    assert re.fullmatch(r"[0-9a-f]{64}", result)


# =========================================================
# 14. Deterministic output
# =========================================================

# Repeated calls with identical input must produce identical hashes.
def test_repeated_calls_produce_same_hash():
    attributes = {
        "fabric": ["cotton", "linen"],
        "fit": "regular",
        "weight": 1.0,
    }

    first_hash = recipe_hash(1, attributes)
    second_hash = recipe_hash(1, attributes)

    assert first_hash == second_hash


# =========================================================
# 15. Unsupported Python data structures
# =========================================================

# Tuples are not accepted as JSON arrays.
def test_tuple_inside_attributes_is_rejected():
    attributes = {
        "fabric": ("cotton", "linen")
    }

    with pytest.raises(TypeError):
        recipe_hash(1, attributes)


# Sets are not accepted as JSON arrays.
def test_set_inside_attributes_is_rejected():
    attributes = {
        "fabric": {"cotton", "linen"}
    }

    with pytest.raises(TypeError):
        recipe_hash(1, attributes)


# Unsupported structures must also be rejected when nested.
def test_nested_unsupported_structure_is_rejected():
    attributes = {
        "details": {
            "fabric": ("cotton", "linen")
        }
    }

    with pytest.raises(TypeError):
        recipe_hash(1, attributes)
