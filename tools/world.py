"""world.py OUT : the test world, 4096 x 4096 m. height.r32 (2048 x 2048 floats, metres, north row first), density.png (1024 x 1024, white = full forest), world.json"""
import numpy as np, numba as nb, sys, json, os
from PIL import Image
from scipy.ndimage import gaussian_filter as GF, zoom
out=sys.argv[1]; os.makedirs(out,exist_ok=True); N=2048; W=4096.
rng=np.random.default_rng(11)
def noise(cells,seed):
    r=np.random.default_rng(seed); g=r.normal(size=(cells+4,cells+4)); z=zoom(g,(N/ cells),order=3)[:, :]; o=int(1.5*N/cells); z=z[o:o+N,o:o+N]; return z/z.std()
def fbm(c,o,seed,g=.5): return sum(noise(c*2**i,seed+i)*g**i for i in range(o))
y,x=np.mgrid[0:N,0:N]/N
ridge=1-np.sqrt(fbm(3,5,20,.48)**2+.05)*.75
base=fbm(2,3,3,.45)
h=95*ridge+48*base+9*fbm(10,5,40,.5)
# a valley with a lake through the middle, hills rising to the edges
c=.5+.10*np.sin(y*5.0+.6)+.04*np.sin(y*13); d=np.abs(x-c); val=1-np.exp(-(d/.17)**2)
rim=np.clip(((x-.5)**2+(y-.5)**2)**.5*2-.35,0,1)
h=(h-h.min())*.62*(.16+.84*val)+rim*150*(.4+.6*val)+18*(y-.5)
@nb.njit(cache=True)
def erode(h,drops,seed):
    np.random.seed(seed); n=h.shape[0]
    for _ in range(drops):
        px=np.random.random()*(n-3)+1;py=np.random.random()*(n-3)+1;dx=0.;dy=0.;sp=1.;wa=1.;se=0.
        for s in range(90):
            ix=int(px);iy=int(py);u=px-ix;v=py-iy
            a=h[iy,ix];b=h[iy,ix+1];c=h[iy+1,ix];d=h[iy+1,ix+1]
            gx=(b-a)*(1-v)+(d-c)*v;gy=(c-a)*(1-u)+(d-b)*u;H=a*(1-u)*(1-v)+b*u*(1-v)+c*(1-u)*v+d*u*v
            dx=dx*.12-gx*.88;dy=dy*.12-gy*.88;l=(dx*dx+dy*dy)**.5
            if l<1e-6:break
            dx/=l;dy/=l;qx=px+dx;qy=py+dy
            if qx<1 or qy<1 or qx>=n-2 or qy>=n-2:break
            jx=int(qx);jy=int(qy);u2=qx-jx;v2=qy-jy
            H2=h[jy,jx]*(1-u2)*(1-v2)+h[jy,jx+1]*u2*(1-v2)+h[jy+1,jx]*(1-u2)*v2+h[jy+1,jx+1]*u2*v2
            dh=H2-H;cap=max(-dh,.02)*sp*wa*3.0
            if se>cap or dh>0:
                q=min(dh,se) if dh>0 else (se-cap)*.25
                se-=q;h[iy,ix]+=q*(1-u)*(1-v);h[iy,ix+1]+=q*u*(1-v);h[iy+1,ix]+=q*(1-u)*v;h[iy+1,ix+1]+=q*u*v
            else:
                q=min((cap-se)*.25,-dh);se+=q
                for oy in range(-1,3):
                    for ox in range(-1,3):
                        w=max(0.,2.-((ox-u)**2+(oy-v)**2)**.5)/9.6;yy=iy+oy;xx=ix+ox
                        if 0<=yy<n and 0<=xx<n:h[yy,xx]-=q*w
            sp=min((max(sp*sp-dh*2.,0.))**.5,6.);wa*=.985;px=qx;py=qy
erode(h,350000,5); h=GF(h,.7); h=h.astype(np.float32)
lake=float(np.quantile(h[700:1400,700:1400],.13)); h-=lake; water=0.
k=h<1.5; h=np.where(h<0,h*.55-.15,h)      # shallow shores, water level is 0
gy,gx=np.gradient(h,2.); sl=np.hypot(gx,gy)
clear=np.clip((fbm(18,4,70,.55)+1.55)*1.5,0,1); mead=np.clip((fbm(7,3,90,.5)+1.75)*2.2,0,1)
den=np.clip((h-.7)/1.6,0,1)*np.clip((1.05-sl)/.3,0,1)*(.10+.90*clear)*(.05+.95*mead)
den=GF(den,1.2)
h.astype('<f4').tofile(out+'/height.r32')
D=den.reshape(1024,2,1024,2).mean((1,3)); Image.fromarray((np.clip(D,0,1)*255+.5).astype(np.uint8)).save(out+'/density.png')
json.dump(dict(size=W,height_px=N,density_px=1024,height_min=float(h.min()),height_max=float(h.max()),water=0.0),open(out+'/world.json','w'))
L=np.array([-.6,.55,-.6]);nrm=np.dstack([-gx,np.ones_like(h),-gy]);nrm/=np.linalg.norm(nrm,axis=2)[...,None];s=np.clip((nrm*L/np.linalg.norm(L)).sum(2),0,1)
im=np.dstack([s*.6+.2]*3)*np.dstack([1-.5*den,1-.2*den,1-.6*den]);im[h<0]=[.15,.3,.45];Image.fromarray((im*255).clip(0,255).astype(np.uint8)).resize((1024,1024)).save(sys.argv[2])
print(h.min(),h.max(),'mean density',D.mean(),'water',(h<0).mean(),'slope',np.quantile(sl,[.5,.9,.99]))
