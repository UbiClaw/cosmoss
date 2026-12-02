# Optional runtime tools

The [content-addressed uv wheel](https://ubiclaw.pages.dev/app/cosmoss/runtime/79af8c9b885b507a82087e45161a4bda7f2382682867dc95f7e6d22514ac844d.whl) is an unmodified copy of the upstream PyPI artifact.
It is used only after the user requests a local AI environment, never during
basic app startup. Its SHA-256 and executable SHA-256 are pinned in the signed app.
The wheel includes its upstream MIT/Apache-2.0 licenses. Sources:
https://github.com/astral-sh/uv/tree/0.9.25
https://pypi.org/project/uv/0.9.25/
