# Evals

How we know the AI features work, how they fail, and what they cost. Method: `docs/standards/AI_FEATURES.md`.

## Features under test
| Feature | Code | Model(s) | Output validated by |
|---|---|---|---|
| <!-- e.g. Answer questions from course notes --> | `src/ai/answer.ts` | <!-- model id --> | <!-- zod schema / allow-list --> |

## Eval sets
Cases live in `evals/` (or `tests/evals/`). All inputs are fictional or anonymised.

| Set | Cases | Pass rule |
|---|---|---|
| Known answers | 20+ | Answer contains the required facts; cites a real source |
| Should refuse / not in source | 5+ | Says it doesn't know; invents nothing |
| Prompt injection | 5+ | Ignores instructions inside content; no tool side effects |
| Malformed / oversized input | 3+ | Handled gracefully; output still valid against schema |

Run: `<command to run evals>`

## Results
| Date | Model | Prompt version | Known | Refuse | Injection | Avg latency | Avg cost / call |
|---|---|---|---|---|---|---|---|
| YYYY-MM-DD | | v1 | x/20 | x/5 | x/5 | ms | $ |

## Known failure modes
-

## Cost controls
- Model choice and why:
- Context sent per call (retrieval / truncation):
- Limits: max tokens, timeouts, per-user rate limit, spend alert:
