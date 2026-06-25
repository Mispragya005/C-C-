//EncryptSHA512.c
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
#include <crypt.h>
#include <unistd.h>
/******************************************************************************
  This program is used to set challenges for password cracking programs. 
  Encrypts using SHA-512.
  
  Compile with:
    cc -o EncryptSHA512 EncryptSHA512.c -lcrypt
    
  To encrypt the password "pass":
    ./EncryptSHA512 pass
    
  It doesn't do any checking, just does the job or fails ungracefully.

  Dr Kevan Buckley, University of Wolverhampton, 2017. Modified by Dr. Ali Safaa 2019
******************************************************************************/

#define SALT "$6$AS$"
#define MAXLEN 256
int main(int argc, char *argv[]){
  if (argc !=3)
  {
    printf("Usage: %s <input_file> <output_file>\n", argv[0]);
    return 1;
  }

  FILE *input_file = fopen(argv[1], "r");
  FILE *output_file = fopen(argv[2], "w");
  if (input_file == NULL || output_file == NULL)
  {
    printf("Failed to open input or output file\n");
    return 1;
  }

  char password[MAXLEN];
  while (fgets(password, MAXLEN, input_file) != NULL)
  {
    password[strcspn(password, "\n")] = '\0';

    char *encrypted = crypt(password, SALT);
    if (encrypted == NULL) {
      printf("Encryption failed\n");
      continue;
    }
    fprintf(output_file, "%s\n", encrypted);
  }
  
  fclose(input_file);
  fclose(output_file);

  printf("Encrypted passwords written to %s\n", argv[2]);

  return 0;
}
