# Class Clock frontend visual system

**Status:** Implemented on `feat/student-frontend-dark-magnetic-redesign`; awaiting final CI and review.

## Direction

Both the Student workspace and Admin console use a midnight-indigo visual system rather than the previous white and forest-green palette.

- Page background: deep ink/navy with restrained violet and blue ambient gradients.
- Surfaces: layered navy/charcoal cards with visible cool-toned borders.
- Primary accent: violet/indigo.
- Secondary accent: cyan.
- Status colours remain semantic: green for successful sync/verification, amber for pending/warnings, red/pink for errors or destructive actions.
- Text hierarchy uses high-contrast near-white headings, cool grey-blue supporting text and violet section labels.

The visual refresh changes presentation only. It does not change authentication, authorization, data models, database policies, API contracts, Storage access, or deployment settings.

## Magnetic action behaviour

Primary actions use a small pointer-follow interaction:

- Maximum translation is capped at 7 CSS pixels in each axis.
- The pointer response is proportional to the pointer's position relative to the button centre.
- The button returns smoothly to its resting position when the pointer leaves or is cancelled.
- Touch pointer input is ignored.
- The effect is disabled when `prefers-reduced-motion: reduce` is active.
- Buttons remain native HTML buttons, preserving keyboard activation, focus states, disabled states, form submission and screen-reader semantics.

Magnetic movement is intentionally subtle. It should not pull surrounding layout, alter hit targets, or interfere with touch interaction.

## Existing feature preservation

The Student workspace's existing sections remain in place: overview, timetable, attendance, exams, courses, study planner, focus timer and habits. Cloud workspace loading/saving, sync retry, legacy data import, timetable conflict checks and PWA controls are unchanged.

The Admin console's existing server-side authorization, institution scope, MFA, matric-verification and Course Representative workflows are unchanged. The assignment action receives the same magnetic treatment as Student primary actions.

## Responsive and accessibility requirements

- Preserve the existing responsive breakpoints and mobile navigation behaviour.
- Keep all controls usable with keyboard and touch.
- Retain visible focus indicators and semantic button labels.
- Disable decorative pointer motion for touch and reduced-motion users.
- Keep animations short and restrained; do not add large animation dependencies.
- Verify the Student and Admin production builds, TypeScript, lint, unit tests, dependency audit and frontend secret scan before merging.

## Release boundary

This branch is a UI-only proposal. It must be reviewed and validated before merging into `integration/student-backend-frontend`. It must not be merged directly into `main` or deployed to production without the existing release gates.


## Additional video-reference interactions (Student preview)

- **3D hero parallax:** already implemented on the decorative clock illustration. It is limited to fine pointers, desktop widths and users who have not requested reduced motion.
- **Magnetic / reactive primary actions:** already implemented with a 7px movement cap; touch and reduced-motion input remain static.
- **Exploded timetable details:** expanding a class reveals its day, duration and venue as separate staggered detail surfaces. The existing keyboard/touch-operable disclosure remains the control; the animation is decorative and reduced-motion safe.
- **Page-reacts spotlight:** the Student content surface responds subtly to desktop pointer position with a low-contrast ambient highlight. It is disabled on touch devices and for reduced-motion users.
- Effects intentionally not added: liquid distortion, particle portraits, ASCII portraits, dither explosions, and decorative image galleries. They have no clear academic workflow benefit, would require image assets or add avoidable CPU/battery cost, and would make the student workspace noisier.
