// CudaGeneratePasswords.cu
#include <stdio.h>
#include <stdlib.h>
#include <cuda_runtime.h>

#define TOTAL_PASSWORDS 67600
#define ENC_LEN 11   // 10 chars + '\0'

__device__ void cudaCrypt(char *raw, char *enc) {

    enc[0] = raw[0] + 2;
    enc[1] = raw[0] - 2;
    enc[2] = raw[0] + 1;
    enc[3] = raw[1] + 3;
    enc[4] = raw[1] - 3;
    enc[5] = raw[1] - 1;
    enc[6] = raw[2] + 2;
    enc[7] = raw[2] - 2;
    enc[8] = raw[3] + 4;
    enc[9] = raw[3] - 4;
    enc[10] = '\0';

    for (int i = 0; i < 10; i++) {
        if (i < 6) {
            if (enc[i] > 122) enc[i] = (enc[i] - 122) + 97;
            else if (enc[i] < 97) enc[i] = (97 - enc[i]) + 97;
        } else {     // digits
            if (enc[i] > 57) enc[i] = (enc[i] - 57) + 48;
            else if (enc[i] < 48) enc[i] = (48 - enc[i]) + 48;
        }
    }
}

__global__ void generateKernel(char *d_output) {

    int idx = blockIdx.x * blockDim.x + threadIdx.x;
    if (idx >= TOTAL_PASSWORDS) return;

    char raw[5];
    raw[0] = 'a' + (idx / 2600);
    raw[1] = 'a' + (idx / 100) % 26;
    raw[2] = '0' + (idx / 10) % 10;
    raw[3] = '0' + (idx % 10);
    raw[4] = '\0';

    char enc[ENC_LEN];
    cudaCrypt(raw, enc);

    for (int i = 0; i < ENC_LEN; i++) {
        d_output[idx * ENC_LEN + i] = enc[i];
    }
}

int main() {

    char *d_passwords;
    char *h_passwords = (char *)malloc(TOTAL_PASSWORDS * ENC_LEN);

    cudaMalloc(&d_passwords, TOTAL_PASSWORDS * ENC_LEN);

    int threads = 256;
    int blocks = (TOTAL_PASSWORDS + threads - 1) / threads;

    generateKernel<<<blocks, threads>>>(d_passwords);
    cudaDeviceSynchronize();

    cudaMemcpy(h_passwords, d_passwords,
               TOTAL_PASSWORDS * ENC_LEN,
               cudaMemcpyDeviceToHost);

    FILE *fp = fopen("Cuda_passwords.txt", "w");
    for (int i = 0; i < TOTAL_PASSWORDS; i++) {
        fprintf(fp, "%s\n", &h_passwords[i * ENC_LEN]);
    }
    fclose(fp);

    cudaFree(d_passwords);
    free(h_passwords);

    printf("Cuda_passwords.txt generated (67600 passwords)\n");
    return 0;
}
