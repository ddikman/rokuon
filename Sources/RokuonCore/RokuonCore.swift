// RokuonCore: the shared kernel. UI-free and tiny by rule.
// It will own time formatting, file naming, audio file info, supported audio types, app directories, the ticker and
// the logger. Something moves here only when a second feature needs it. Depends on nothing and is not
// main-actor by default: its types are plain values that are `Sendable`.
// This stub exists so the target builds; the first real source file replaces it.
