# Friends and challenges

[Historical online plan.](implementation-plan.md) The single-player release starts games against the local engine.

The first native flow is **find by username → send a request → accept friendship → challenge**. Challenges require an accepted friendship. Keep saved matches accessible by their IDs. Development clients use a match code during the friends rollout. The launch placement of existing invites is tracked under [D6](decisions.md#open-choices).

## Entry points and privacy

- Search by the visible in-game handle. Return only the fields required to identify the account and check action availability. Keep provider identities, credentials, email addresses, and trust histories out of lookup results.
- Show separate lists for friends, received requests, sent requests, and challenges. A user can find and challenge an accepted friend from either the Friends list or their own Play screen once challenge eligibility allows it.
- Show pending and accepted status with direction. A received friend request offers **Accept** and **Decline**. An outgoing request offers **Cancel**. An accepted friend offers **Challenge** and **Remove friend**.
- A private challenge is between two named accounts and keeps its terms when accepted. Use a stable internal player ID for the relationship and match link. The UI displays current handles.
- The launch policy must choose discovery, blocking, request budgets, and optional presence. Proposed privacy fixtures include a blocked pair, a hidden account if supported, repeated requests, and no access to another user's nonpublic challenge. If blocking is exposed, both directions lose permission to send new challenges. Existing chess results and in-progress match authority remain governed by match policy.

## Friendship transitions

Use a canonical pair key for two accounts, plus request sender and recipient, so reciprocal requests and races cannot create duplicate relationships. Authorize the actor through the app session and scope each read to its participant.

| State | Actor and action | Result |
| --- | --- | --- |
| None | Either player sends a valid request | Pending from that player to the other |
| Pending | Recipient accepts | Accepted friendship |
| Pending | Recipient declines or sender cancels | Ended request |
| Accepted | Either player removes friendship | Ended friendship |
| Pending or accepted | Either player blocks, if offered | Apply the block policy and remove applicable social invitations |

Decide whether sending a reciprocal request means accept or shows the existing incoming request. Test both options before selecting a UI. Repeated submissions for the same current request return its existing state. A notification must never reopen an ended request.

## Challenge terms and transitions

A challenge contains challenger, recipient, time control, rating pool, color policy, and server expiry. Every played challenge with an adjudicated result counts toward Elo. The recipient sees those terms and the rated status before accepting. Check the existing friendship and requested settings on creation and again at acceptance. Preserve the exact accepted settings on the created match. Changing terms requires a new challenge request or an explicit revision flow approved at Gate 0.

| State | Actor and action | Result |
| --- | --- | --- |
| Pending | Recipient accepts and eligibility still holds | Create one match and associate it with the challenge |
| Pending | Recipient declines | Declined, no match |
| Pending | Challenger cancels | Canceled, no match |
| Pending | Server expiry passes | Expired, no match |
| Accepted | Recipient repeats acceptance or either participant opens challenge | Return the existing match ID |

The server writes the accepted transition and correct two match seats in the same transaction. A unique challenge-to-match reference prevents duplicate game creation. Validate requester and offer terms inside that transaction. If cancel and accept race, return the resolved state with the associated match when one exists. An expiry job can clean old requests, but an accept command evaluates the expiry directly using server time.

## Contract candidates

| Operation | Authorization and payload direction |
| --- | --- |
| Search players | Signed-in caller, bounded exact or prefix handle search, minimal account view. |
| List friends and requests | Caller owns the returned relationship view. Support bounded pages or cursors. |
| Send, accept, decline, cancel, or remove friendship | Mutation requires the correct participant and expected current state. |
| Send a challenge | Signed-in challenger, accepted friend account ID, and valid match settings. |
| List challenges | Caller is challenger or recipient. Return status, fixed settings, and match ID only when accepted. |
| Accept, decline, or cancel | Actor matches transition. Accept returns the existing game on retry. |

Use the current SQLite implementation through its repository boundary. New tables can hold canonical friend pairs, challenge records with version and expiry, and the optional block records if approved. Add an internal endpoint ownership matrix and index requests by participant and active status. Retain enough ended-request metadata to render state and investigate repeats according to the storage and privacy policy.

## Acceptance scenarios

- Two simultaneous friend requests yield one relationship and an intelligible response on each device.
- Two accepts of the same challenge produce the same match and only one pair of seats.
- An expired or canceled challenge cannot create a match. A nonparticipant cannot read the challenge or change its status.
- Existing match IDs continue to resolve after migration. Test match codes continue to start an untimed fixture game.
- The accepted game displays the same settings the recipient saw before accepting. The first turn is legal and a reconnect opens the same board.
- Challenge notifications remain useful after refresh. The initial UI can poll or pull status through the existing transport model. Decide native push delivery or presence only if the first release needs it.
