# Local vendor changes

Base: upstream DelphiAST `38402535ad6018b981f08920836aac99b554cb86` (Support is not and not in).

- DS-812: keep the multiline string scanner at its terminal NUL when a newline
  or quote scan reaches EOF. The unconditional increment read past the buffer,
  producing nondeterministic EOF error coordinates. Tokenization before EOF,
  parser refusals and the existing exception X/Y mapping remain unchanged.
