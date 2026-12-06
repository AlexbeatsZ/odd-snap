#include "../native/longsnap-core.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
static uint32_t color(int x, int y) {
    uint32_t v = (uint32_t)x * 2654435761u ^ (uint32_t)y * 2246822519u;
    v ^= v >> 13; v *= 3266489917u; return (v & 0x00ffffffu) | 0xff000000u;
}
static void fill(uint32_t *pixels, int width, int height, int offset, int header, int footer) {
    for (int y = 0; y < height; ++y) for (int x = 0; x < width; ++x) {
        int source = y < header ? y : y >= height - footer ? 900000 + y : y + offset;
        pixels[y * width + x] = color(x, source);
    }
}
static void sequence(int width, int height, int step, int frames, int header, int footer) {
    uint32_t *input = malloc((size_t)width * height * 4);
    void *s = ls_create(width,height,50000,256u*1024*1024); assert(s);
    for (int n = 0; n < frames; ++n) {
        fill(input,width,height,n*step,header,footer);
        assert(ls_append(s,(uint8_t*)input,width*4)==1);
        assert(ls_height(s)==height+n*step);
        assert(ls_append(s,(uint8_t*)input,width*4)==0);
    }
    int result_height = ls_height(s);
    uint32_t *output = malloc((size_t)width*result_height*4);
    assert(ls_copy(s,(uint8_t*)output,width*4));
    for (int y = 0; y < result_height; ++y) for (int x = 0; x < width; ++x) {
        int source = y >= result_height-footer ? 900000 + height - (result_height-y) : y;
        if (output[y*width+x] != color(x,source)) { fprintf(stderr,"pixel mismatch %dx%d row %d\n",width,height,y); abort(); }
    }
    assert(ls_stored_bytes(s)==(uint64_t)width*result_height*4);
    ls_destroy(s); free(input); free(output);
}
int main(void) {
    sequence(320,240,51,12,0,0);
    sequence(320,240,51,12,20,16);
    sequence(128,96,1,30,4,4);
    sequence(8,8,1,8,0,0);
    uint32_t input[128*128];
    void *s=ls_create(128,128,300,1u<<20); assert(s);
    fill(input,128,128,0,0,0); assert(ls_append(s,(uint8_t*)input,512)==1);
    fill(input,128,128,50,0,0); assert(ls_append(s,(uint8_t*)input,512)==1);
    fill(input,128,128,400,0,0); assert(ls_append(s,(uint8_t*)input,512)==-1); assert(ls_height(s)==178);
    fill(input,128,128,20,0,0); assert(ls_append(s,(uint8_t*)input,512)==-1); assert(ls_height(s)==178);
    fill(input,128,128,90,0,0); assert(ls_append(s,(uint8_t*)input,512)==1);
    for(int o=140;o<=190;o+=50){fill(input,128,128,o,0,0);assert(ls_append(s,(uint8_t*)input,512)>0);}
    assert(ls_height(s)==300); assert(ls_append(s,(uint8_t*)input,512)==2); ls_destroy(s);
    s=ls_create(128,128,50000,128*4*150); assert(s);
    fill(input,128,128,0,0,0); assert(ls_append(s,(uint8_t*)input,512)==1);
    fill(input,128,128,50,0,0); assert(ls_append(s,(uint8_t*)input,512)==2); assert(ls_height(s)==150); ls_destroy(s);
    assert(!ls_create(0,100,1000,1u<<20)); assert(ls_append(NULL,NULL,0)==-2);
    memset(input,0,sizeof(input)); s=ls_create(128,128,50000,1u<<20);
    assert(ls_append(s,(uint8_t*)input,512)==1); input[0]=0xffffffff;
    assert(ls_append(s,(uint8_t*)input,512)==-1); assert(ls_height(s)==128); ls_destroy(s);
    /* A 1080p, 100-viewport capture. PNG encoding and screen capture are excluded. */
    int w=1920,h=1080,frames=100,step=240;
    uint32_t *large=malloc((size_t)w*h*4); s=ls_create(w,h,50000,256u*1024*1024);
    double early=0,late=0; clock_t total=0;
    for(int n=0;n<frames;++n){
        fill(large,w,h,n*step,0,0); clock_t start=clock();
        assert(ls_append(s,(uint8_t*)large,w*4)==1);
        clock_t elapsed=clock()-start; total+=elapsed;
        if(n>=1&&n<21)early+=(double)elapsed/CLOCKS_PER_SEC;
        if(n>=80)late+=(double)elapsed/CLOCKS_PER_SEC;
    }
    printf("{\"checks\":\"passed\",\"frames\":%d,\"width\":%d,\"height\":%d,\"output_height\":%d,\"append_cpu_ms\":%.3f,\"early_mean_ms\":%.3f,\"late_mean_ms\":%.3f,\"stored_bytes\":%llu}\n",frames,w,h,ls_height(s),total*1000.0/CLOCKS_PER_SEC,early*50,late*50,(unsigned long long)ls_stored_bytes(s));
    ls_destroy(s);free(large);return 0;
}
