/* Fake coding-agent TUI for the demo recording (demo/demo.tape).
   Compiled to demo/work/bin/opencode by demo/setup.sh: a real
   executable named "opencode", so tmux reports it as the pane's
   current command and briefing's discovery recognises the pane the
   same way it recognises a live agent. It sets the pane title,
   prints a banner, then echoes the opening lines of each received
   prompt prefixed with ▸. The instance label is argv[1]. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <termios.h>
#include <unistd.h>

/* Remove a bracketed-paste marker wrapping `text` in place: the
   start marker rides on the payload's first line and the end marker
   on its last, so every line is checked for both. */
static void strip_paste_markers(char *text) {
  if (strncmp(text, "\033[200~", 6) == 0) {
    memmove(text, text + 6, strlen(text + 6) + 1);
  }
  size_t len = strlen(text);
  if (len >= 6 && memcmp(text + len - 6, "\033[201~", 6) == 0) {
    text[len - 6] = '\0';
  }
}

int main(int argc, char **argv) {
  const char *raw_label = argc > 1 ? argv[1] : "instance";
  /* The label goes into an OSC title escape; drop control characters
     so it cannot smuggle sequences of its own. Labels here are
     demo-controlled, so this is belt-and-braces, not a boundary. */
  char label[128];
  size_t label_len = 0;
  for (const char *p = raw_label; *p && label_len + 1 < sizeof label; p++) {
    if ((unsigned char)*p >= 0x20) {
      label[label_len++] = *p;
    }
  }
  label[label_len] = '\0';
  printf("\033]2;opencode %s\007", label);
  printf("opencode · %s\n", label);
  fflush(stdout);

  /* A real agent TUI reads raw input; without this the tty echoes
     the pasted prompt back into the pane. Canonical mode stays on,
     so Enter still completes the final line. */
  struct termios tio;
  if (tcgetattr(STDIN_FILENO, &tio) == 0) {
    tio.c_lflag &= ~(tcflag_t)ECHO;
    tcsetattr(STDIN_FILENO, TCSANOW, &tio);
  }

  char line[1024];
  int shown = 0;
  while (fgets(line, sizeof line, stdin)) {
    size_t len = strlen(line);
    while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r')) {
      line[--len] = '\0';
    }
    strip_paste_markers(line);
    char *text = line;
    /* Echo only the opening lines: a resolved prompt is far longer
       than the pane, and its first lines are the readable proof of
       delivery. The rest is consumed silently. */
    if (shown < 3) {
      printf("▸ %s\n", text);
      fflush(stdout);
    } else if (shown == 3) {
      printf("▸ …\n");
      fflush(stdout);
    }
    shown++;
  }
  return 0;
}
