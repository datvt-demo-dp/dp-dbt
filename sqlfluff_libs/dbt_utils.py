"""Stubs for the dbt_utils macros this project uses.

sqlfluff's Jinja templater can lint this project's SQL without a Snowflake
connection, but only if the macros it calls exist. These return SQL text that is
*shaped* like what dbt_utils produces -- enough for the parser to see valid
Snowflake, which is the point. They are never used by dbt itself.
"""


def safe_divide(numerator: str, denominator: str) -> str:
    return f"({numerator} / nullif({denominator}, 0))"


def generate_surrogate_key(field_list: list) -> str:
    fields = ", ".join(f"coalesce(cast({f} as varchar), '')" for f in field_list)
    return f"md5(concat_ws('-', {fields}))"
