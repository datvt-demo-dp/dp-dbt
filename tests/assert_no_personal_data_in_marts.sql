/*
    No column tagged `meta: {pii: true}` upstream exists in a mart.

    The reporting role, and so Metabase, reads the marts and nothing else. That
    makes this boundary the place to check. It reads what was actually built,
    so a `select *` is caught as well as a column somebody typed.

    It matches names: a personal column under a new name gets through. Tag
    columns where they enter, and review renames.
*/

-- depends_on: {{ ref('dim_users') }}

{{ personal_data_in_marts() }}
