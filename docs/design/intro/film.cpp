#include <cairo/cairo.h>
#include <cmath>
#include <cstdio>
#include <algorithm>
#include <random>
using namespace std;
// Portrait canvas. The scene is drawn in the units of the original 960-wide
// square, scaled to the width and centred at 41% of the height so the lower
// third stays free for the app's captions.
constexpr int W=1080,H=1920;
constexpr double K=W/960.,CX=W/2.,CY=787;
constexpr double TOP=-CY/K,BOTTOM=(H-CY)/K;
constexpr double pi=M_PI;
unsigned char tex[2][1024][2048][3],buf[H][W][4];
cairo_t *c;
double t;
double smooth(double a,double b){double x=clamp((t-a)/(b-a),0.,1.);return x*x*(3-2*x);}
void ink(double a,int rgb=0xf4f1ea){cairo_set_source_rgba(c,(rgb>>16)/255.,(rgb>>8&255)/255.,(rgb&255)/255.,a);}
void ring(double r,double a,double len=1,int rgb=0xf4f1ea,double width=1.6){
 ink(a,rgb);cairo_set_line_width(c,width);cairo_arc(c,0,0,r,-pi/2,2*pi*len-pi/2);cairo_stroke(c);
}
void dot(double x,double y,double r,double a,int col=0xf4f1ea){
 ink(a,col);cairo_arc(c,x,y,r,0,2*pi);cairo_fill(c);
}
void halo(double x,double y,double r,double a,double red,double green,double blue){
 auto p=cairo_pattern_create_radial(x,y,0,x,y,r);
 cairo_pattern_add_color_stop_rgba(p,0,red,green,blue,a);
 cairo_pattern_add_color_stop_rgba(p,.58,red,green,blue,a*.22);
 cairo_pattern_add_color_stop_rgba(p,1,red,green,blue,0);
 cairo_set_source(c,p);cairo_paint(c);cairo_pattern_destroy(p);
}
// A background glow stretched to the tall canvas.
void wash(double x,double y,double r,double a,double red,double green,double blue){
 cairo_save(c);cairo_translate(c,x,y);cairo_scale(c,1,1.6);halo(0,0,r,a,red,green,blue);cairo_restore(c);
}
// Orthographic sphere intersections, rotating spherical UVs and directional light.
void globe(int map,double cx,double cy,double radius,double lon,double phase,double tilt){
 cairo_surface_flush(cairo_get_target(c));
 double ct=cos(tilt),st=sin(tilt),lx=sin(phase),lz=cos(phase);
 double px=CX+K*cx,py=CY+K*cy,pr=K*radius;
 for(int j=max(0,int(py-pr-2));j<min(H,int(py+pr+3));j++)
 for(int i=max(0,int(px-pr-2));i<min(W,int(px+pr+3));i++){
 double x=(i+.5-px)/pr,y=(j+.5-py)/pr,d=1-x*x-y*y;
 if(d<=0)continue;
 double z=sqrt(d),u=2048*(.5+(atan2(x*ct-y*st,z)+lon)/(2*pi)+2),v=clamp(1024*(.5+asin(clamp(x*st+y*ct,-1.,1.))/pi),0.,1022.);
 int X=int(u)%2048,Y=int(v),xx=(X+1)%2048;
 double a=u-floor(u),b=v-Y;
 double light=pow(max(0.,(lx*x+lz*z-.34*y)*.947),.6),rim=pow(1-z,3);
 double alpha=min(1.,pr*d*.5);
 for(int k=0;k<3;k++){
 double m=(tex[map][Y][X][k]*(1-a)+tex[map][Y][xx][k]*a)*(1-b)+(tex[map][Y+1][X][k]*(1-a)+tex[map][Y+1][xx][k]*a)*b;
 double h=map?(max(12.,(m-145)*1.85+130)*(.065+light*1.18)*(1.12-.12*k)+rim*light*42):
 (m*(.045+light*(.71+.2*k))+(.18+light)*rim*(35+70*k)+light*(k==2?21:0));
 auto &p=buf[j][i][2-k];p=clamp((1-alpha)*p+alpha*(h+5),0.,255.);
 }}
 cairo_surface_mark_dirty(cairo_get_target(c));
}
void numeral(const char *s,double x,double size,double a,int col){
 cairo_select_font_face(c,"Georgia",CAIRO_FONT_SLANT_NORMAL,CAIRO_FONT_WEIGHT_NORMAL);
 cairo_set_font_size(c,size);cairo_text_extents_t e;cairo_text_extents(c,s,&e);
 ink(a,col);cairo_move_to(c,x-e.width/2-e.x_bearing,-e.height/2-e.y_bearing);cairo_show_text(c,s);
}
// A meteor at a quiet moment: a short ivory streak with a fading tail.
void meteor(double start,double x0,double y0,double x1,double y1){
 double u=(t-start)/.75;
 if(u<=0||u>=1)return;
 double e=1-(1-u)*(1-u),hx=x0+(x1-x0)*e,hy=y0+(y1-y0)*e;
 double len=hypot(x1-x0,y1-y0),tail=min(150.,len*e);
 double tx=hx-(x1-x0)/len*tail,ty=hy-(y1-y0)/len*tail,a=sin(pi*u);
 auto p=cairo_pattern_create_linear(tx,ty,hx,hy);
 cairo_pattern_add_color_stop_rgba(p,0,.96,.95,.92,0);
 cairo_pattern_add_color_stop_rgba(p,1,.96,.95,.92,.75*a);
 cairo_set_source(c,p);cairo_set_line_width(c,1.5);cairo_set_line_cap(c,CAIRO_LINE_CAP_ROUND);
 cairo_move_to(c,tx,ty);cairo_line_to(c,hx,hy);cairo_stroke(c);cairo_pattern_destroy(p);
 cairo_set_line_cap(c,CAIRO_LINE_CAP_BUTT);
 dot(hx,hy,1.8,.9*a);halo(hx,hy,9,.5*a,.95,.92,.82);
}
// A ring of light that leaves the centre once on each beat of the score.
void pulse(double beat,int rgb){
 double u=(t-beat)/1.6;
 if(u<0||u>=1)return;
 double grow=1-pow(1-u,3);
 ring(230+560*grow,.55*(1-u)*(1-u),1,rgb,.6+2.2*(1-u));
}
// A few stars joined by lines that draw themselves, one after another.
void constellation(const double (*p)[2],int n,double from,double to,double gone){
 double out=1-smooth(gone,gone+1.1);
 if(t<from||out<=0)return;
 for(int i=0;i<n;i++)dot(p[i][0],p[i][1],i==0?2.6:2,.75*smooth(from+i*.3,from+i*.3+.4)*out,i==0?0xdfee6b:0xf4f1ea);
 double drawn=(n-1)*smooth(from,to);
 ink(.34*out);cairo_set_line_width(c,1.1);
 for(int i=0;i<n-1&&i<drawn;i++){
 double f=min(1.,drawn-i);
 cairo_move_to(c,p[i][0],p[i][1]);
 cairo_line_to(c,p[i][0]+(p[i+1][0]-p[i][0])*f,p[i][1]+(p[i+1][1]-p[i][1])*f);cairo_stroke(c);
 }
}
// Upper: below the status bar on every phone. Lower: in the band between the
// chart and the captions, inside the width a phone shows.
const double upper[5][2]={{-330,-485},{-205,-543},{-92,-473},{40,-525},{168,-437}};
const double lower[4][2]={{120,420},{225,352},{318,400},{372,318}};
void frame(){
 ink(1,0x0a0a0b);cairo_paint(c);
 double p=smooth(4.7,7.6),q=smooth(11.6,14.25),s=smooth(18,20.8),end=smooth(21.4,25.9);
 wash(-100,-75,575,.25*(1-p)+.08,.1,.23,.56);
 wash(100,20,500,.16*p+.18*s,.54,.19,.09);
 mt19937 rng(927);
 // Same density as the square cut over the taller canvas.
 int span=int(BOTTOM-TOP)+60,count=1060*span/1080;
 for(int i=0;i<count;i++){
 double x=fmod(rng()%1100+t*(.55+(i%5)*.45),1100.)-550,y=int(rng()%span)+TOP-30;
 double a=(.08+.55*pow((rng()%100)/100.,3))*(.85+.15*sin(i+1.25*t));
 dot(x,y,.5+(i%11)*.09,a);
 if(i%83==0)halo(x,y,7,a,.95,.85,.66);
 }
 // Faint dust rising from the bottom edge through the caption area.
 mt19937 dust(4211);
 for(int i=0;i<110;i++){
 double x0=int(dust()%1000)-500,start=dust()%1000,speed=14+dust()%26,phase=(dust()%628)/100.;
 double rise=fmod(start+speed*t,560.),y=BOTTOM+10-rise,x=x0+9*sin(phase+.35*t);
 double a=(.10+.12*((dust()%100)/100.))*min(1.,rise/80)*min(1.,(560-rise)/160);
 dot(x,y,1+(i%4)*.35,a,0xf4e6c8);
 }
 meteor(2.6,250,-640,40,-470);
 meteor(11.1,-380,-600,-140,-430);
 meteor(17.9,330,-520,120,-380);
 constellation(upper,5,6.6,9.6,11.6);
 constellation(lower,4,7.4,10,11.6);
 double appear=smooth(.1,1.5),chart=smooth(5.5,7.5),wheel=smooth(8.2,10.5);
 double r=388-117*smooth(-1,5)-108*p-94*q+120*s-60*end;
 double x=-220+218*smooth(-1.2,5.8),y=30-40*smooth(0,5);
 double f=1-smooth(11.6,13.6);
 cairo_save(c);cairo_translate(c,x,y);
 ring(r+33,.58*appear*f,appear);
 ring(r+45,.23*appear*f);
 for(int i=0;i<120;i++){
 double angle=i*pi/60+t*.032;
 double h=r+50;ink((i%10?.36:.9)*appear*f);
 cairo_set_line_width(c,i%10?1.2:2.4);
 cairo_move_to(c,h*cos(angle),h*sin(angle));h+=i%10?7:20;
 cairo_line_to(c,h*cos(angle),h*sin(angle));cairo_stroke(c);
 }
 cairo_restore(c);
 if(t>5&&t<14){
 cairo_save(c);cairo_rotate(c,(1-chart)*.8+wheel*.1);
 for(int j=0;j<3;j++){
 cairo_rotate(c,pi/4);double h=245-16*j;
 ink(chart*f*(j==2?.24:.70),j==1?0xff996f:0xf4f1ea);cairo_set_line_width(c,1.8);
 cairo_rectangle(c,-h,-h,2*h,2*h);cairo_stroke(c);}
 cairo_restore(c);
 ring(377,.85*wheel*f,wheel,0xada2ff,2.3);
 ring(391,.36*wheel*f);
 for(int i=0;i<12;i++){
 double a=i*pi/6+.42*wheel;dot(cos(a)*377,sin(a)*377,i%3?4:8,wheel*f,i%3?0xf4f1ea:0xdfee6b);
 }}
 double orbit=smooth(12.6,14.6)*(1-s);
 ring(300,.66*orbit);ring(318,.33*orbit);
 for(int i=0;i<9;i++){
 double a=(i-2)*2*pi/9+t*.055;
 dot(cos(a)*300,sin(a)*300,8,orbit,0xdfee6b);
 }
 pulse(7.5,0xdfee6b);pulse(10.5,0xdfee6b);pulse(14.6,0xdfee6b);pulse(16.8,0xdfee6b);pulse(21.4,0xff9a5c);
 double e=smooth(18.6,21.4);
 if(e>0){
 halo(0,0,446,e,1,.26,.05);halo(0,0,280,e,1,.57,.18);
 dot(0,0,201,e,0xff7544);dot(0,0,194,e,0xffd59a);
 }
 double travel=smooth(3.9,7.4);
 if(t<8)globe(0,x-800*travel,y+165*travel,r,1.8-.115*t,-1.53+.22*t,.27);
 double mx=334-336*travel, my=-173+171*travel;
 double size=64+99*travel-103*q+137*s-108*end;
 double theta=-pi/2+(t-14.6)*.42;
 double around=q*(1-s)*300;
 // The Moon's path, drawn behind it while it circles.
 double trail=smooth(13,13.8)*(1-smooth(18.2,19));
 if(trail>0&&around>1){
 cairo_set_line_width(c,2.2);
 for(int k=0;k<28;k++){
 double a0=theta-1.5*(k+1)/28,a1=theta-1.5*k/28;
 ink(.72*trail*pow(1-k/28.,1.6),0xdfee6b);
 cairo_arc(c,mx,my,around,a0,a1);cairo_stroke(c);
 }}
 mx+=around*cos(theta)+end*225;
 my+=around*sin(theta)-end*148;
 globe(1,mx,my,size,.15*cos(t*.6),-.88+.57*sin(t*.49)-2.23*e+end*2.36,-.23);
 if(t<5.6){
 double a=appear*(1-smooth(3.1,4.0));double h=-.57+.1*t;
 double xx=x+r*cos(h),yy=y+r*sin(h);ink(a*.65);cairo_move_to(c,xx,yy);cairo_line_to(c,mx+(xx-mx)*size/hypot(xx-mx,yy-my),my+(yy-my)*size/hypot(xx-mx,yy-my));cairo_stroke(c);
 dot(xx,yy,10,a,0xdfee6b);cairo_save(c);cairo_translate(c,xx,yy);ring(23,.9*a);cairo_restore(c);
 }
 if(t>=12.6&&t<19.2){
 double show=smooth(12.9,13.6)*(1-smooth(17.9,18.9)),split=smooth(13.6,14.6),sum=smooth(15.6,16.8);
 double offset=51+74*split-48*sum;
 numeral("2",-offset,163,show*(1-sum),0xf4f1ea);numeral("4",offset,163,show*(1-sum),0xf4f1ea);
 numeral("+",0,91,split*show*(1-sum),0xdfee6b);numeral("6",0,198+36*sum,show*sum,0xdfee6b);}
 if(t>18.9){
 ring(260,.56*e,e);ring(348,.27*e,e);
 for(int j=0;j<3;j++){
 cairo_save(c);cairo_rotate(c,(j-1)*.28-.48+t*.016);cairo_scale(c,1,.64+.09*j);ring(365+18*j,.5*e,e);cairo_restore(c);}
 double a=t*.34;globe(0,346*cos(a),346*sin(a),81*e+.01,2-.1*t,-.72,.2);
 halo(-150,-127,115,e*(1-end),1,.77,.38);
 }
 cairo_surface_flush(cairo_get_target(c));fwrite(buf,1,sizeof buf,stdout);
}
// No argument: every frame. A number: only the frame at that second.
int main(int argc,char** argv){
 for(int i=0;i<2;i++){auto file=fopen(i?"moon.rgb":"earth.rgb","rb");if(!file||fread(tex[i],1,sizeof tex[i],file)!=sizeof tex[i])return 1;fclose(file);}
 auto surface=cairo_image_surface_create_for_data(&buf[0][0][0],CAIRO_FORMAT_RGB24,W,H,W*4);
 c=cairo_create(surface);cairo_translate(c,CX,CY);cairo_scale(c,K,K);
 int only=argc>1?int(atof(argv[1])*24+.5):-1;
 for(int i=0;i<624;i++){t=i/24.;if(only<0||i==only)frame();}
}
