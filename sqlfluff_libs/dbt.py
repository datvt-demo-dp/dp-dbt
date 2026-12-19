"""Stubs for the dbt built-in macro namespace, for Jinja-templated linting."""


def current_timestamp() -> str:
    return "current_timestamp()"


def dateadd(datepart: str, interval: str, from_date_or_timestamp: str) -> str:
    return f"dateadd({datepart}, {interval}, {from_date_or_timestamp})"


def datediff(first_date: str, second_date: str, datepart: str) -> str:
    return f"datediff({datepart}, {first_date}, {second_date})"


def date_trunc(datepart: str, date: str) -> str:
    return f"date_trunc('{datepart}', {date})"


def last_day(date: str, datepart: str) -> str:
    return f"last_day({date}, '{datepart}')"
