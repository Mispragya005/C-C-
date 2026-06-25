#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <cuda_runtime.h>

#define MAX_PASSWORDS 100000
#define HASH_LEN 92
#define RAW_LEN 4
#define ENC_LEN 11

#define TOTAL_CUDA_PASSWORDS 67600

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
        } else {
            if (enc[i] > 57) enc[i] = (enc[i] - 57) + 48;
            else if (enc[i] < 48) enc[i] = (48 - enc[i]) + 48;
        }
    }
}

__global__ void crackKernel(
    char *file_hashes,
    int total_file_hashes,
    char *cuda_hashes,
    char *cuda_raw_passwords,
    char *results,
    int *found_flags
) {
    int idx = blockIdx.x * blockDim.x + threadIdx.x;
    if (idx >= total_file_hashes) return;

    for (int j = 0; j < TOTAL_CUDA_PASSWORDS; j++) {
        char *file_hash = &file_hashes[idx * HASH_LEN];
        char *cuda_hash = &cuda_hashes[j * HASH_LEN];

        int match = 1;
        for (int k = 0; k < HASH_LEN; k++) {
            if (file_hash[k] != cuda_hash[k]) {
                match = 0;
                break;
            }
        }

        if (match) {
            found_flags[idx] = 1;
            char *res = &results[idx * RAW_LEN];
            char *raw = &cuda_raw_passwords[j * RAW_LEN];
            for (int k = 0; k < RAW_LEN; k++) res[k] = raw[k];
            break;
        }
    }
}

int main(int argc, char *argv[]) {
    if (argc != 4) {
        printf("Usage: %s <file_hashes.txt> <cuda_hashes.txt> <output_file>\n", argv[0]);
        return 1;
    }

    FILE *f_file_hashes = fopen(argv[1], "r");
    FILE *f_cuda_hashes = fopen(argv[2], "r");
    if (!f_file_hashes || !f_cuda_hashes) {
        printf("Error opening input files\n");
        return 1;
    }

    int file_count = 0;
    char buffer[HASH_LEN + 2];
    while (fgets(buffer, sizeof(buffer), f_file_hashes)) file_count++;
    fseek(f_file_hashes, 0, SEEK_SET);

    char *h_file_hashes = (char *)malloc(file_count * HASH_LEN);
    char *h_cuda_hashes = (char *)malloc(TOTAL_CUDA_PASSWORDS * HASH_LEN);
    char *h_cuda_raw = (char *)malloc(TOTAL_CUDA_PASSWORDS * RAW_LEN);
    char *h_results = (char *)malloc(file_count * RAW_LEN);
    int *h_flags = (int *)malloc(file_count * sizeof(int));
    memset(h_flags, 0, file_count * sizeof(int));

    for (int i = 0; i < file_count; i++) {
        fgets(buffer, sizeof(buffer), f_file_hashes);
        buffer[strcspn(buffer, "\n")] = 0;
        memcpy(&h_file_hashes[i * HASH_LEN], buffer, HASH_LEN);
    }
    fclose(f_file_hashes);

    FILE *f_cuda = fopen("Cuda_passwords.txt", "r");
    for (int i = 0; i < TOTAL_CUDA_PASSWORDS; i++) {
        char raw[5];
        char enc[ENC_LEN];

        fscanf(f_cuda, "%s", enc);
        fscanf(f_cuda, "%s", raw);
        raw[4] = '\0';
        memcpy(&h_cuda_raw[i * RAW_LEN], raw, RAW_LEN);
        fgets(buffer, sizeof(buffer), f_cuda_hashes);
        buffer[strcspn(buffer, "\n")] = 0;
        memcpy(&h_cuda_hashes[i * HASH_LEN], buffer, HASH_LEN);
    }
    fclose(f_cuda);
    fclose(f_cuda_hashes);

    char *d_file_hashes, *d_cuda_hashes, *d_cuda_raw, *d_results;
    int *d_flags;

    cudaMalloc(&d_file_hashes, file_count * HASH_LEN);
    cudaMalloc(&d_cuda_hashes, TOTAL_CUDA_PASSWORDS * HASH_LEN);
    cudaMalloc(&d_cuda_raw, TOTAL_CUDA_PASSWORDS * RAW_LEN);
    cudaMalloc(&d_results, file_count * RAW_LEN);
    cudaMalloc(&d_flags, file_count * sizeof(int));

    cudaMemcpy(d_file_hashes, h_file_hashes, file_count * HASH_LEN, cudaMemcpyHostToDevice);
    cudaMemcpy(d_cuda_hashes, h_cuda_hashes, TOTAL_CUDA_PASSWORDS * HASH_LEN, cudaMemcpyHostToDevice);
    cudaMemcpy(d_cuda_raw, h_cuda_raw, TOTAL_CUDA_PASSWORDS * RAW_LEN, cudaMemcpyHostToDevice);
    cudaMemset(d_flags, 0, file_count * sizeof(int));

    int threads = 256;
    int blocks = (file_count + threads - 1) / threads;

    crackKernel<<<blocks, threads>>>(d_file_hashes, file_count,
                                     d_cuda_hashes, d_cuda_raw,
                                     d_results, d_flags);
    cudaDeviceSynchronize();

    cudaMemcpy(h_results, d_results, file_count * RAW_LEN, cudaMemcpyDeviceToHost);
    cudaMemcpy(h_flags, d_flags, file_count * sizeof(int), cudaMemcpyDeviceToHost);

    FILE *out = fopen(argv[3], "w");
    for (int i = 0; i < file_count; i++) {
        if (h_flags[i]) {
            fprintf(out, "%c%c%c%c\n",
                    h_results[i * RAW_LEN],
                    h_results[i * RAW_LEN + 1],
                    h_results[i * RAW_LEN + 2],
                    h_results[i * RAW_LEN + 3]);
        }
    }
    fclose(out);

    printf("Recovered passwords written to %s\n", argv[3]);

    free(h_file_hashes);
    free(h_cuda_hashes);
    free(h_cuda_raw);
    free(h_results);
    free(h_flags);

    cudaFree(d_file_hashes);
    cudaFree(d_cuda_hashes);
    cudaFree(d_cuda_raw);
    cudaFree(d_results);
    cudaFree(d_flags);

    return 0;
}
