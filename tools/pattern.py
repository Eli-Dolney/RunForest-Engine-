"""Makes pattern.bin: 4 lists of 3328 spots in a square that repeats. Every spot fills about the largest gap left, so the first N of a list are always spread evenly."""
import numpy as np, numba as nb, sys
N=3328;V=4
@nb.njit(cache=True)
def run(N,M,seed):
    np.random.seed(seed); C=np.random.random((M,2)); D=np.full(M,9.); O=np.zeros((N,2)); k=0
    for i in range(N):
        O[i]=C[k]
        best=-1.;kk=0
        for j in range(M):
            dx=abs(C[j,0]-O[i,0]);dy=abs(C[j,1]-O[i,1]);dx=min(dx,1-dx);dy=min(dy,1-dy);d=dx*dx+dy*dy
            if d<D[j]:D[j]=d
            v=D[j]
            if v>best:best=v;kk=j
        # not always the very best gap: a little chance hides the grid that pure filling makes
        t=best*(.55+.45*np.random.random()); s=np.random.randint(M)
        for q in range(M):
            j=(s+q)%M
            if D[j]>=t:kk=j;break
        k=kk
    return O
A=np.stack([run(N,60000,i+1) for i in range(V)])
(np.clip(A*65536,0,65535).astype('<u2')).tofile(sys.argv[1])
