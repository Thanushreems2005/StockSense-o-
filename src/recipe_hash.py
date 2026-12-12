
"""
StockSense O - Recipe Hash Canonicalization

Contract version: 1
Hash algorithm: SHA-256

Purpose:
Generate a deterministic hash from a recipe's category_id
and canonical attributes.

Equivalent recipes must produce identical hashes.
Meaningfully different recipes must produce different hashes.
"""

import hashlib
import json
import math

from decimal import Decimal


# Identifies the canonicalization rules used by this module.
# If these rules change in the future, increment this version.
HASH_VERSION = 1


# Internal marker indicating that an attribute should be omitted.
OMIT = object()


def _canonical_number(value):
    """
    Convert a number into a consistent decimal representation.

    Examples:
        1       -> 1
        1.0     -> 1
        1.500   -> 1.5
        0.0     -> 0

    Decimal is used to avoid unnecessary floating-point precision loss.
    """

    # Reject NaN and infinity because they are not valid JSON numbers.
    if not value.is_finite():
        raise ValueError("Non-finite numbers are not supported.")

    # Treat positive and negative zero identically.
    if value == 0:
        return "0"

    # Use fixed-point notation to avoid exponent-format differences.
    result = format(value, "f")

    # Remove unnecessary zeros after the decimal point.
    if "." in result:
        result = result.rstrip("0").rstrip(".")

    return result


def _canonical_json(value):
    """
    Serialize normalized data into deterministic JSON.

    Object keys are sorted alphabetically.
    Numbers use canonical representations.
    Strings use consistent JSON escaping.
    """

    # Check booleans before integers because Python treats bool
    # as a subclass of int.
    if isinstance(value, bool):
        return "true" if value else "false"

    # Integers have an exact decimal representation.
    if isinstance(value, int):
        return str(value)

    # Convert floats using their shortest decimal representation.
    if isinstance(value, float):
        if not math.isfinite(value):
            raise ValueError("Non-finite numbers are not supported.")

        value = Decimal(str(value))

    # Canonicalize Decimal values without converting them to float.
    if isinstance(value, Decimal):
        return _canonical_number(value)

    # Serialize strings using JSON escaping.
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)

    # Preserve the order of lists.
    # Their ordering has already been handled during normalization.
    if isinstance(value, list):
        items = [_canonical_json(item) for item in value]
        return "[" + ",".join(items) + "]"

    # Sort dictionary keys to make key order irrelevant.
    if isinstance(value, dict):
        if not all(isinstance(key, str) for key in value):
            raise TypeError("Recipe attribute keys must be strings.")

        items = []

        for key in sorted(value):
            serialized_key = json.dumps(key, ensure_ascii=False)
            serialized_value = _canonical_json(value[key])

            items.append(serialized_key + ":" + serialized_value)

        return "{" + ",".join(items) + "}"

    if value is None:
        return "null"

    raise TypeError(
        f"Unsupported recipe attribute type: {type(value).__name__}"
    )


def _normalize(value, ordered_attributes, current_key=None):
    """
    Recursively normalize recipe attributes.

    Rules:
    - Trim whitespace and lowercase strings.
    - Omit null object attributes.
    - Remove null and empty-string array elements.
    - Treat arrays as unordered sets by default.
    - Preserve order for explicitly ordered attributes.
    - Remove duplicates from unordered arrays.
    - Apply normalization recursively to nested structures.
    """

    # Null values are omitted.
    if value is None:
        return OMIT

    # Normalize strings.
    if isinstance(value, str):
        return value.strip().lower()

    # Normalize nested objects.
    if isinstance(value, dict):
        normalized = {}

        for key, item in value.items():

            if not isinstance(key, str):
                raise TypeError("Recipe attribute keys must be strings.")

            normalized_item = _normalize(
                item,
                ordered_attributes,
                current_key=key,
            )

            # Omit null values and arrays that become empty.
            if normalized_item is not OMIT:
                normalized[key] = normalized_item

        return normalized

    # Normalize arrays.
    if isinstance(value, list):
        normalized_items = []

        for item in value:
            normalized_item = _normalize(
                item,
                ordered_attributes,
            )

            # Remove null elements and nested arrays that become empty.
            if normalized_item is OMIT:
                continue

            # Remove empty strings after trimming.
            if isinstance(normalized_item, str) and normalized_item == "":
                continue

            normalized_items.append(normalized_item)

        # An array with no remaining elements is omitted.
        if not normalized_items:
            return OMIT

        # Explicitly ordered attributes preserve order and duplicates.
        if current_key in ordered_attributes:
            return normalized_items

        # All other arrays behave as unordered sets.
        # Canonical JSON provides a stable way to identify duplicates.
        unique_items = {
            _canonical_json(item): item
            for item in normalized_items
        }

        # Sorting the canonical representations gives deterministic order.
        return [
            unique_items[key]
            for key in sorted(unique_items)
        ]

    # Preserve numeric and boolean data types.
    if isinstance(value, (bool, int, float, Decimal)):
        return value

    raise TypeError(
        f"Unsupported recipe attribute type: {type(value).__name__}"
    )


def _normalize_attributes(attributes, ordered_attributes):
    """
    Normalize the complete recipe attribute dictionary.
    """

    if not isinstance(attributes, dict):
        raise TypeError("Recipe attributes must be a dictionary.")

    if not all(isinstance(key, str) for key in attributes):
        raise TypeError("Recipe attribute keys must be strings.")

    normalized = {}

    for key, value in attributes.items():

        normalized_value = _normalize(
            value,
            ordered_attributes,
            current_key=key,
        )

        if normalized_value is not OMIT:
            normalized[key] = normalized_value

    return normalized


def generate_recipe_hash(
    category_id,
    attributes,
    ordered_attributes=(),
):
    """
    Generate a SHA-256 hash for a recipe.

    Parameters:
        category_id:
            Integer category identifier from PostgreSQL.

        attributes:
            Recipe attributes supplied as a Python dictionary.

        ordered_attributes:
            Names of attributes whose arrays must preserve order.

    Returns:
        A 64-character lowercase hexadecimal SHA-256 hash.

    Important:
        category_id is included in the hash.
        taxonomy_version is excluded.
        HASH_VERSION is stored separately in PostgreSQL.
    """

    # Validate the category identifier.
    if isinstance(category_id, bool) or not isinstance(category_id, int):
        raise TypeError("category_id must be an integer.")

    # Validate the ordered-attribute declaration.
    if isinstance(ordered_attributes, str):
        raise TypeError("ordered_attributes must be a collection of names.")

    try:
        ordered_attributes = frozenset(ordered_attributes)
    except TypeError:
        raise TypeError(
            "ordered_attributes must be an iterable collection of names."
        ) from None

    if not all(isinstance(key, str) for key in ordered_attributes):
        raise TypeError("Ordered attribute names must be strings.")

    # Normalize the recipe attributes.
    normalized_attributes = _normalize_attributes(
        attributes,
        ordered_attributes,
    )

    # Build the canonical recipe identity payload.
    # taxonomy_version and SKU colour/size are deliberately excluded.
    payload = {
        "category_id": category_id,
        "attributes": normalized_attributes,
    }

    # Convert the payload into deterministic JSON.
    canonical_payload = _canonical_json(payload)

    # Encode the JSON as UTF-8 bytes.
    payload_bytes = canonical_payload.encode("utf-8")

    # Generate and return the SHA-256 hexadecimal digest.
    return hashlib.sha256(payload_bytes).hexdigest()
