// SPDX-License-Identifier: GPL-3.0-or-later
// Lockstep bench: sys/ascal.vhd against rtl/x68030/ascal_030.vhd. Each scaler
// has its own frame buffer with the same random waits; every output is
// compared on every clock of its domain.
// usage: Vtop <seed> <frames> <W> <H> <hmargin> <vmargin> <inW> <inH> <mode> <vrr> <interlace> [<W2> <H2> <hm2> <vm2>]
// With W2 the output format changes half way. The two then need not stay on
// the same clock, so the second half compares whole frames of a still picture.
#include "Vtop.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <deque>
struct Mem { uint8_t m[1<<19]; std::deque<std::pair<uint32_t,int>> q; uint32_t wa=0; int wl=0; };
static Mem M[2];
int main(int c,char**v){
  int a[16]={1,8,160,120,0,0,96,64,0,0,0,0,0,0,0,0}; for(int i=1;i<c&&i<16;i++) a[i-1]=atoi(v[i]);
  int seed=a[0],frames=a[1],W=a[2],H=a[3],hm=a[4],vm=a[5],iw=a[6],ih=a[7],mode=a[8],vrr=a[9],inter=a[10],W2=a[11],H2=a[12],hm2=a[13],vm2=a[14];
  std::mt19937 ri(seed),rm(seed*77+1),rp(seed+5);
  Vtop*t=new Vtop; 
  auto fmt=[&](int w,int h,int mx,int my){ t->hdisp=w;t->hsstart=w+8;t->hsend=w+16;t->htotal=w+40;t->hmin=mx;t->hmax=w-mx-1;
    t->vdisp=h;t->vsstart=h+3;t->vsend=h+6;t->vtotal=h+12;t->vmin=my;t->vmax=h-my-1;t->vrrmax=h+10; };
  fmt(W,H,hm,vm); t->mode=mode; t->vrr=vrr; t->reset_na=0; t->o_ce=0; t->eval();
  uint64_t ti=11000,to=3367,ta=5000,now=0; int x=0,y=0,ph=0,f=0,pn=0; 
  long n=0,bad=0,badm=0,lit=0,first=-1,an=0; int fr=0; bool second=false; int pvs=0;
  uint32_t crc[2]={0,0},last[2]={0,0}; long hp[2]={0,0},vp[2]={0,0},hl[2]={0,0},vl[2]={0,0}; int qh[2]={0,0},qv[2]={0,0}; int vsn[2]={0,0}; long px[2]={0,0},lpx[2]={0,0};
  int still=W2!=0;
  while(true){
    now=ti<to?(ti<ta?ti:ta):(to<ta?to:ta);
    if(now>200000) t->reset_na=1; if(now>400000&&!t->o_ce&&!t->o_clk) t->o_ce=1;
    bool pi=false,po=false,pa=false;
    if(ti==now){ t->i_clk^=1; pi=t->i_clk; ti+=11000; }
    if(to==now){ t->o_clk^=1; po=t->o_clk; to+=3367; }
    // sample the bus as the scalers drive it before this edge
    int wt=t->wt; struct{int rd,wr,bc;uint32_t ad;uint32_t wd[4];int be;} b[2];
    if(ta==now){ t->avl_clk^=1; pa=t->avl_clk; ta+=5000;
      b[0].rd=t->r_re;b[0].wr=t->r_wr;b[0].bc=t->r_bc;b[0].ad=t->r_ad;b[0].be=t->r_be; b[1].rd=t->n_re;b[1].wr=t->n_wr;b[1].bc=t->n_bc;b[1].ad=t->n_ad;b[1].be=t->n_be;
      for(int i=0;i<4;i++){b[0].wd[i]=t->r_wd[i];b[1].wd[i]=t->n_wd[i];} }
    t->eval();
    if(pa){
      int ok=(rm()%100)<85;
      for(int k=0;k<2;k++){ Mem&m=M[k]; uint32_t rd[4]={0,0,0,0}; int dv=0;
        if(!m.q.empty()&&ok){ auto&q=m.q.front(); memcpy(rd,&m.m[(q.first*16)&0x7ffff],16); dv=1; q.first++; if(!--q.second) m.q.pop_front(); }
        if(!wt){ if(b[k].rd) m.q.push_back({b[k].ad,b[k].bc});
          if(b[k].wr){ if(!m.wl){m.wl=b[k].bc;m.wa=b[k].ad;} for(int i=0;i<16;i++) if(b[k].be>>i&1) m.m[((m.wa*16)&0x7ffff)+i]=((uint8_t*)b[k].wd)[i]; m.wa++; m.wl--; } }
        if(k){t->n_dv=dv;memcpy(&t->n_rd[0],rd,16);} else {t->r_dv=dv;memcpy(&t->r_rd[0],rd,16);} }
      t->wt=(rm()%100)<20; an++;
      if(!second&&(b[0].rd!=b[1].rd||b[0].wr!=b[1].wr||(b[0].rd|b[0].wr&&(b[0].ad!=b[1].ad||b[0].bc!=b[1].bc))||(b[0].wr&&memcmp(b[0].wd,b[1].wd,16)))) badm++;
    }
    if(pi){
      if(pn<4096){ t->poly_a=pn; t->poly_dw=still?((pn&3)==1?256:0):rp()%1024; t->poly_wr=1; pn++; } else t->poly_wr=0;
      ph^=1; t->i_ce=ph;
      if(ph){ t->i_vs=y>=ih+3&&y<ih+6; t->i_hs=x>=iw+6&&x<iw+14; t->i_de=y<ih&&x<iw;
        t->i_rgb=still?((x*5+y*3)&255)<<16|((x*y)&255)<<8|((x+y*7)&255):(ri()&0xff00ff)|((x*3+y+f*5)&255)<<8;
        if(++x==iw+24){x=0; if(++y==ih+10){y=0;f++; if(inter) t->i_fl^=1;}} }
    }
    if(po&&t->o_ce){
      n++;
      if(!second){ bool e=t->r_hs!=t->n_hs||t->r_vs!=t->n_vs||t->r_de!=t->n_de||t->r_vbl!=t->n_vbl||t->r_brd!=t->n_brd||t->r_ll!=t->n_ll||t->r_rgb!=t->n_rgb;
        if(e){ bad++; if(first<0) first=n; } }
      if(t->r_de&&t->r_rgb) lit++;
      int hs[2]={t->r_hs,t->n_hs},vs[2]={t->r_vs,t->n_vs},de[2]={t->r_de,t->n_de}; uint32_t p[2]={t->r_rgb,t->n_rgb};
      for(int k=0;k<2;k++){ hp[k]++;vp[k]++; if(de[k]){crc[k]=(crc[k]<<5|crc[k]>>27)^p[k]*2654435761u;px[k]++;}
        if(hs[k]&&!qh[k]){hl[k]=hp[k];hp[k]=0;} if(vs[k]&&!qv[k]){vl[k]=vp[k];vp[k]=0;last[k]=crc[k];crc[k]=0;lpx[k]=px[k];px[k]=0;vsn[k]++;} qh[k]=hs[k];qv[k]=vs[k]; }
      if(t->r_vs&&!pvs){ fr++; if(fr==frames&&W2) { printf("before the change: clocks=%ld mismatches=%ld bus=%ld\n",n,bad,badm); second=true; } }
      // change in the middle of a line in the middle of the picture
      if(second&&fr==frames&&vp[0]==(long)(H/2)*(W+40)+37+seed%W) fmt(W2,H2,hm2,vm2);
      pvs=t->r_vs;
      if((!W2&&fr==frames)||(W2&&vsn[0]>=2*frames&&vsn[1]>=2*frames&&vp[0]>300&&vp[1]>300)||n>60000000){
        printf("clocks=%ld bus clocks=%ld lit=%ld mismatches=%ld bus=%ld first=%ld\n",n,an,lit,bad,badm,first);
        bool same=last[0]==last[1]&&hl[0]==hl[1]&&vl[0]==vl[1]&&lpx[0]==lpx[1];
        if(W2) printf("after: line %ld/%ld frame %ld/%ld pixels %ld/%ld picture %08x/%08x\n",hl[0],hl[1],vl[0],vl[1],lpx[0],lpx[1],last[0],last[1]);
        bool pass=!bad&&!badm&&lit>1000&&n<60000000&&(!W2||same); puts(pass?"PASS":"FAIL"); return !pass;
      }
    }
    t->eval();
  }
}
