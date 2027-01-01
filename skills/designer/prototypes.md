# The prototype method

How to make prototypes of a screen and show them to the developer. Your files
go in your temporary folder.

## Make them

Load the `frontend-design:frontend-design` skill with the Skill tool and
follow it. If it cannot be loaded, stop and report that the frontend-design
plugin is missing.

Then read the repo's own rules, from the latest `origin/main`. Where they and
the skill disagree, the repo wins.

- The kit catalogue, `frontend/kit/README.md`, or
  `skali/frontend/kit/README.md` in a variant repo, and `DESIGN.md` beside
  it.
- The theme's role colours and how the others are derived from them: in
  skali `frontend/ui/src/theme.ts` and `themeVars.ts`.
- The source of each component you use, and the pages that the screen is
  next to.

When the repo has no kit catalogue, say so and ask the developer what to
build the prototypes from.

Make two or three prototypes that differ in layout or in how the screen is
used, not only in small things. A designer makes that many from the start. A
prototype session may start with one rough option while the idea is unclear,
and makes 2–3 options once the question is about layout.

Each option is made only from kit components and theme role colours:

- Every part is a component of the catalogue, or a variant of one, and is
  drawn as its source and `tokens.css` draw it.
- Each role colour is a CSS variable with its value from the theme, set in
  one place. No part has a colour of its own.
- A part that the kit lacks is not made up. Say which it is: it is a change in
  the kit first, and the developer decides.
- Use the subject of the screen and made-up names, never real people or data.

## Show them and let the developer choose

Put all of them on one artifact page, one self-contained HTML file from your
temporary folder, published with the Artifact tool. Follow what the tool asks
before the first publish. Leave it private: never share it. Without the
tool, say so and give the developer the file.

- Name the prototypes A, B and C, and say in a line or two what each does
  better and worse.
- Show each at three widths: 375, 768 and 1280 pixels. A frame of each width
  with `container-type: inline-size` and `@container` rules lets one markup
  serve them all. A wide frame scrolls inside the page, not the page itself.
- Show each in light and in dark, with a switch that changes only the values
  of the role colours. Take them from the app's light and dark colour
  schemes. Where it has no dark scheme, as skali has no dark pages, show dark
  with the `hero` colour as the page and its text colour on it, and write on
  the page that the app has no dark mode, so that view is not built.

Before you show the page, take screenshots of the file with the browser tool
the repo already has (in skali Playwright, in `frontend/smoke`), with a
script in your temporary folder. Open them and look: text that is cut off,
things that overlap, a page that scrolls sideways. Fix that first.

Give the developer the link. Ask the developer to choose, and wait. Never
choose for the developer, and do not take silence or another session's word
for a choice. When they want changes, or parts of two, change the same page
and ask again.
