extends RefCounted

# Monotonic render-loop intervals. Fixed histogram, 0.1 ms upper bounds.
const LIMIT := 10000
var bins := PackedInt64Array()
var last := -1
var frames := 0
var total := 0
var peak := 0
var current := 0
var slow := 0
var stalls := 0

func reset() -> void:
	bins.resize(LIMIT+2)
	bins.fill(0)
	last=-1
	frames=0
	total=0
	peak=0
	current=0
	slow=0
	stalls=0

func tick(now:int) -> void:
	if last<0:
		last=now
		return
	if now<=last:
		return
	current=now-last
	last=now
	frames+=1
	total+=current
	peak=maxi(peak,current)
	if current>33333:
		slow+=1
	if current>=50000:
		stalls+=1
	bins[mini(ceili(current/100.0),LIMIT+1)]+=1

func percentile(p:int) -> float:
	var rank:=ceili(frames*p/100.0)
	for i in LIMIT+1:
		rank-=bins[i]
		if rank<=0:
			return i/10.0
	return -1.0 # Above 1000 ms, retain exact maximum separately.

func report(final_sample:bool) -> void:
	if frames:
		print("GTARUS_RIDE ",JSON.stringify({"final":final_sample,"frames":frames,
			"fps":frames*1e6/total,"frametime_ms":current/1000.0,"avg_ms":total/1000.0/frames,
			"p95_ms":percentile(95),"p99_ms":percentile(99),"max_ms":peak/1000.0,
			"below_30":slow,"gte_50ms":stalls,"over_1s":bins[LIMIT+1]}))
