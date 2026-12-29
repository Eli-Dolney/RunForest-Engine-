"""hillside.py WORLD : opens a steep meadow in density.png (the grassy hillside of the video)"""
import numpy as np,sys
from PIL import Image
from scipy.ndimage import gaussian_filter as G
p=sys.argv[1]+'/density.png'; d=np.asarray(Image.open(p)).astype(float)/255
z,x=np.mgrid[0:1024,0:1024]*4-2046.; X,Z=1088,-1632
# along the slope and down it
a=(x-X)*.54+(z-Z)*.84; b=(x-X)*-.84+(z-Z)*.54
n=G(np.random.default_rng(3).normal(size=d.shape),5); n/=n.std()
r=np.hypot(a/230,(b+10)/85)+n*.10
k=np.clip((r-.85)/.18,0,1); edge=np.clip((1.9-r)/.5,0,1)
out=d*k; out=np.maximum(out,edge*k*.9*(d>.02))   # full forest right below and around it
out=np.where(r<.85,.006,out)
Image.fromarray((np.clip(out,0,1)*255+.5).astype(np.uint8)).save(p)
