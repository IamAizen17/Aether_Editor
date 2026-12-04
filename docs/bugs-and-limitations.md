# Bugs and limitations

- The current editor workspace is a foundation UI, not a functional nonlinear editing engine.
- Timeline rows currently represent imported media assets; clip timing, tracks, trimming and keyframes are not implemented.
- Media import copies files into project storage but does not yet provide progress UI, cancellation, duplicate detection or metadata inspection.
- Preview playback and composition rendering are not implemented.
- Project deletion, relinking and recovery are not implemented.
- The unsigned IPA workflow does not produce an installable or TestFlight-ready signed build.
- CI has not yet verified the initial implementation.
