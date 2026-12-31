#ifndef FLOPPY_FILEOPS_H
#define FLOPPY_FILEOPS_H

/* An operation returns NULL on success or a malloc-owned error message. */
char *floppyTransfer(const char *source, const char *destination, int move);
char *floppyTrash(const char *path);
char *floppyOpen(const char *path);
void floppyReveal(char **paths, int count);
char *floppyWriteClipboard(char **paths, int count);
void floppyReadClipboard(void *context, void (*receive)(void *, char *));

#endif
