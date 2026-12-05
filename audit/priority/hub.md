# Free Roam priority pass

## Hub frame time

The previous session ended with a 36.3 ms median in a fresh Studio Play run. Before applying this pass, the same seed, hub camera and 25 loaded chunks produced a **16.6 ms median and 18.3 ms p95**. In that session, temporarily moving the 16 farthest chunks out of the client world gave 16.8 / 18.6 ms. Restoring them gave 16.3 / 21.3 ms. These samples do not reproduce the original slowdown. They do show that the old square streaming window built substantial geometry well outside the visible hub.

The new server checks distance to each chunk's nearest point, unions the requests from the whole crew, and keeps the rally chunk loaded. The 204-stud prefetch distance allows over eight seconds of forward movement at sprint speed. Spawning still builds the adjacent chunks synchronously. A streaming pass now yields after an expensive build instead of attempting two more in the same tick. Studio profile observations are desktop measurements. Real-phone performance remains **not verified**.

[Before measurements](profile-before.json)
