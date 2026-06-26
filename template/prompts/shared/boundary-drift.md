# Ownership-Boundary Repair

Shared guidance for planners and reviewers. Referenced instead of restated.

When a seam touches functionality whose current implementation puts
responsibility in the wrong layer, the plan must include the naturally coupled
repair **or** explicitly defer it with a concrete `CH-NNN` owner and rationale.
Existing drift is not enough reason to leave the boundary wrong in code the seam
already touches.

If including the repair would make the seam too large, request a split or a
specific deferred-cleanup marker — do not silently approve code that preserves
misplaced responsibility.

**Example.** A seam touches provider-backed member/person display read models, and
frontend code currently builds GitHub avatar URLs. The seam should move avatar
derivation into backend/API response construction and have the frontend consume
`avatar_url` — unless that repair is too large for this seam and is explicitly
carved as the next tracked slice.
