---
name: to-tickets
description: Break a spec issue into tracer-bullet sub-issues with blocking edges on GitHub.
disable-model-invocation: true
---

# To tickets

Break a spec (usually a GitHub issue from `to-spec`) into **tickets**: tracer-bullet vertical
slices, each declaring the tickets that block it.

## Steps

1. **Read the source.** The spec issue with every comment, its ADRs, and the code it touches.
   Look for a prefactor that makes the rest easy ("make the change easy, then make the easy change");
   it becomes the first ticket.
2. **Draft vertical slices.**
   - Each slice cuts a narrow but complete path through every layer it needs (rules on the server
     and their Dart port, match loop and opcodes, Nakama client, screen), and ends playable or
     testable on its own: in the prototype, in offline training or in an online match.
   - Each slice fits one fresh context window and one branch and PR (`CLAUDE.md`: one branch,
     one coherent change).
   - A wide mechanical change (renaming an opcode or a payload field, changing a rule constant used
     everywhere) goes expand → migrate in batches → contract, each step its own ticket, so the server
     keeps accepting the clients already in players' hands and every test suite stays green.
3. **Give each ticket its blocking edges**: only the tickets that genuinely gate it.
4. **Quiz the owner.** Show a numbered list: title, "Blokowane przez", what it delivers. Ask whether
   the granularity is right, whether the edges are right, what to merge or split. Iterate until the
   owner approves.
5. **Publish** in dependency order (blockers first) as sub-issues of the spec (`sub_issue_write`, or
   `gh` when the MCP is not available), so each "Blokowane przez" can cite real numbers. Use only
   labels that already exist. Leave the parent issue unchanged apart from the sub-issue links.

Done when: every approved ticket exists, each is a sub-issue of the spec, and every edge points at
a real issue number.

## Ticket template

```markdown
## Rodzic

#N

## Co zbudować

Zachowanie od początku do końca, z perspektywy gracza, nie lista warstw.

## Kryteria akceptacji

- [ ] Kryterium 1 (sprawdzalne testem, w prototypie albo na telefonie)
- [ ] Testy w `server/test/` (i te same przypadki w `client/test/`, gdy zmienia zasady), determinizm przy tym samym seedzie

## Blokowane przez

- #N albo „nic (można zaczynać)”
```

Write no file paths or code in tickets beyond the test folders above: they go stale. A shape that
encodes a decision better than prose (a phase state machine, an opcode payload) may go in, trimmed
to the decision.
