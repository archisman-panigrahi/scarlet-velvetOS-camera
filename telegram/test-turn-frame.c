/* Checks turn-frame.h pixel by pixel. Run: gcc -O2 -o /tmp/t test-turn-frame.c && /tmp/t */
/* SPDX-License-Identifier: MIT */
#include "turn-frame.h"
#include <stdio.h>
#include <time.h>
/* reference: the definition of the tag, pixel by pixel */
static void from(uint32_t x,uint32_t y,uint32_t sw,uint32_t sh,uint32_t tag,uint32_t*sx,uint32_t*sy){
 switch(tag&3){case 0:*sx=x;*sy=y;break;case 1:*sx=y;*sy=sh-1-x;break;case 2:*sx=sw-1-x;*sy=sh-1-y;break;default:*sx=sw-1-y;*sy=x;} if(tag&4)*sx=sw-1-*sx;}
int main(void){ uint32_t sz[][3]={{1280,720,1280},{640,480,640},{320,240,384},{36,20,40}}; int bad=0,n=0;
 for(int k=0;k<4;k++)for(uint32_t tag=0;tag<8;tag++)for(int nv=0;nv<2;nv++){ uint32_t w=sz[k][0],h=sz[k][1],st=sz[k][2]; size_t in=(size_t)st*h*3/2; uint8_t*s=malloc(in); for(size_t i=0;i<in;i++)s[i]=rand();
  uint32_t dw=tag&1?h:w,dh=tag&1?w:h; uint8_t*d=malloc(turn_frame_size(dw,dh)); turn_frame(d,dw,dh,s,st,w,h,tag,nv); uint32_t a,b;
  for(uint32_t y=0;y<dh;y++)for(uint32_t x=0;x<dw;x++){from(x,y,w,h,tag,&a,&b); bad+=d[y*dw+x]!=s[b*st+a];}
  uint8_t*dc=d+dw*dh,*sc=s+st*h; for(uint32_t y=0;y<dh/2;y++)for(uint32_t x=0;x<dw/2;x++){from(x,y,w/2,h/2,tag,&a,&b); if(nv){bad+=dc[y*dw+2*x]!=sc[b*st+2*a]; bad+=dc[y*dw+2*x+1]!=sc[b*st+2*a+1];} else for(int p=0;p<2;p++) bad+=dc[p*dw*dh/4+y*dw/2+x]!=sc[p*st*h/4+b*st/2+a];}
  n++; free(s);free(d);}
 printf("same size: %d cases, %d wrong pixels\n",n,bad);
 /* fitted: smooth picture, compare with the ideal position */
 uint32_t w=1280,h=720; uint8_t*s=malloc(w*h*3/2); for(uint32_t y=0;y<h;y++)for(uint32_t x=0;x<w;x++)s[y*w+x]=20+x*100/w+y*100/h; memset(s+w*h,90,w*h/2);
 for(int up=0;up<2;up++)for(uint32_t tag=0;tag<4;tag++){ uint32_t dw=up?720:1280,dh=up?1280:720; uint8_t*d=malloc(dw*dh*3/2); turn_frame(d,dw,dh,s,w,w,h,tag,0); uint32_t rw=tag&1?h:w,rh=tag&1?w:h,x0=dw,x1=0,y0=dh,y1=0; for(uint32_t y=0;y<dh;y++)for(uint32_t x=0;x<dw;x++)if(d[y*dw+x]!=16){if(x<x0)x0=x;if(x>x1)x1=x;if(y<y0)y0=y;if(y>y1)y1=y;}
  int worst=0; uint32_t fw=x1-x0+1,fh=y1-y0+1; for(uint32_t y=0;y<fh;y+=3)for(uint32_t x=0;x<fw;x+=3){uint32_t a,b;from(x*rw/fw,y*rh/fh,w,h,tag,&a,&b);int e=abs(d[(y0+y)*dw+x0+x]-s[b*w+a]);if(e>worst)worst=e;}
  int c0=d[dw*dh],cm=d[dw*dh+(dh/4)*(dw/2)+dw/4]; printf("output %ux%u tag %u: picture %ux%u at %u,%u, largest difference %d, colour %d outside %d\n",dw,dh,tag,fw,fh,x0,y0,worst,cm,c0); free(d);}
 uint8_t*d=malloc(w*h*3/2); for(uint32_t tag=0;tag<4;tag++){clock_t t=clock(); for(int i=0;i<60;i++)turn_frame(d,tag&1?h:w,tag&1?w:h,s,w,w,h,tag,0); printf("tag %u %.2f ms  ",tag,(clock()-t)*1000.0/CLOCKS_PER_SEC/60);} puts(""); return bad!=0; }
