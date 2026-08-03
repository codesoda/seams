// Lint configuration for the JavaScript in this repo. There is no JS build
// here; this file exists so linters (and the aislop quality gate) know the
// runtime each file actually executes in.
export default [
  {
    // Bake-off workflows are not modules that anyone imports: their source is
    // passed as the `script` argument of the pi workflow tool, which evaluates
    // them with these helpers injected as globals (see tools/bakeoff/README.md
    // "Running"). Declaring them keeps no-undef meaningful for real typos.
    files: ["tools/bakeoff/workflows/*.js"],
    languageOptions: {
      globals: {
        "args": "readonly",
        "agent": "readonly",
        "parallel": "readonly",
        "pipeline": "readonly",
        "phase": "readonly",
        "log": "readonly",
        "budget": "readonly",
        "cwd": "readonly",
      },
    },
  },
];
