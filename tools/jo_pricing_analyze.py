import csv, sys, collections, statistics as st
rows=list(csv.DictReader(open(sys.argv[1])))
camp=collections.defaultdict(list)
for r in rows:
    for k in ("jo_price","jo_level","retries","seed","day","attempt","score","lost","served","total","walked","quits","income","cash_before_shop","cash_after_shop","jo_working","jo_day"):
        r[k]=int(r[k])
    camp[(r["cell"],r["strategy"],r["retries"],r["seed"])].append(r)
def summ(rs):
    days=[r for r in rs if not r["lost"]]
    won= any(r["day"]==6 and not r["lost"] for r in rs)
    inc=collections.defaultdict(int)
    for r in rs: inc[r["day"]]+=r["income"]
    return dict(won=won, days_served=len(days), income=sum(r["income"] for r in rs), inc=inc,
        losses=sum(r["lost"] for r in rs), walks=sum(r["walked"] for r in rs), quits=sum(r["quits"] for r in rs),
        score=st.mean([r["score"] for r in days]) if days else 0, jo_day=max(r["jo_day"] for r in rs),
        grades=[r["grade"] for r in days])
S={k:summ(v) for k,v in camp.items()}
cells=sorted({(k[0],k[1]) for k in S}, key=lambda c:(c[0]!="nojo",c))
seeds=sorted({k[3] for k in S})
out=[]
for ret in (0,3):
  print(f"\n=== retries={ret} ({len(seeds)} seeds)")
  print("cell        strat  week%  jo%  joDay  daysOK  income  P10inc  w10inc  score  A/A+%  walks  quits  payFri%  payWk%  dWeek  dScore  w10dInc")
  for c in cells:
    ss=[S[(c[0],c[1],ret,s)] for s in seeds]; base=[S[("nojo","nojo",ret,s)] for s in seeds]
    price={"nojo":0,"ship45":45,"wed85":85,"wed100":100,"wed115":115}[c[0]]
    incs=sorted(x["income"] for x in ss); n=len(ss); w=max(1,n//10)
    jo=[x for x in ss if x["jo_day"]>0]
    def payday(x,b):
        cum=0
        for d in range(1,7):
            cum+=x["inc"][d]-b["inc"][d]
            if x["jo_day"] and d>=x["jo_day"] and cum>=price: return d
        return None
    pays=[payday(x,b) for x,b in zip(ss,base) if x["jo_day"]>0]
    payFri=100*sum(1 for p in pays if p and p<=5)/n
    payWk=100*sum(1 for p in pays if p)/n
    d=[x["income"]-b["income"] for x,b in zip(ss,base)]
    dsort=sorted(d)
    allg=[g for x in ss for g in x["grades"]]
    row=dict(retries=ret,cell=c[0],strategy=c[1],jo_price=price,seeds=n,
      week_won_pct=round(100*sum(x["won"] for x in ss)/n,1), jo_bought_pct=round(100*len(jo)/n,1),
      jo_first_day_mean=round(st.mean([x["jo_day"] for x in jo]),2) if jo else "",
      days_served_mean=round(st.mean(x["days_served"] for x in ss),2),
      week_income_mean=round(st.mean(incs),1), income_p10=incs[w-1], income_worst10_mean=round(st.mean(incs[:w]),1),
      score_mean=round(st.mean(x["score"] for x in ss),1), a_pct=round(100*sum(g in("A","A+") for g in allg)/max(1,len(allg)),1),
      walks_mean=round(st.mean(x["walks"] for x in ss),2), quits_mean=round(st.mean(x["quits"] for x in ss),2),
      payback_by_fri_pct=round(payFri,1), payback_by_sat_pct=round(payWk,1),
      week_won_delta_vs_nojo=round(100*(sum(x["won"] for x in ss)-sum(b["won"] for b in base))/n,1),
      score_delta_vs_nojo=round(st.mean(x["score"] for x in ss)-st.mean(b["score"] for b in base),1),
      income_delta_vs_nojo_mean=round(st.mean(d),1), income_delta_worst10_mean=round(st.mean(dsort[:w]),1))
    out.append(row)
    print(f"{c[0]:10} {c[1]:6} {row['week_won_pct']:5} {row['jo_bought_pct']:5} {str(row['jo_first_day_mean']):5} {row['days_served_mean']:6} {row['week_income_mean']:7} {row['income_p10']:6} {row['income_worst10_mean']:7} {row['score_mean']:5} {row['a_pct']:5} {row['walks_mean']:5} {row['quits_mean']:5} {row['payback_by_fri_pct']:6} {row['payback_by_sat_pct']:6} {row['week_won_delta_vs_nojo']:5} {row['score_delta_vs_nojo']:5} {row['income_delta_worst10_mean']:6}")
w=csv.DictWriter(open(sys.argv[2],"w",newline=""),fieldnames=list(out[0])); w.writeheader(); w.writerows(out)
# per-day table
dd=collections.defaultdict(lambda: collections.defaultdict(list))
for r in rows:
    if r["attempt"]==0 or r["retries"]==3:
        dd[(r["retries"],r["cell"],r["strategy"],r["day"])]["x"].append(r)
w2=csv.writer(open(sys.argv[3],"w",newline=""))
w2.writerow(["retries","cell","strategy","day","campaigns_reaching_day","service_loss_pct","cash_after_shop_mean","score_mean_served","walks_mean","quits_mean","jo_working_pct"])
for key in sorted(dd):
    rs=dd[key]["x"]; ok=[r for r in rs if not r["lost"]]
    w2.writerow([*key,len(rs),round(100*sum(r["lost"] for r in rs)/len(rs),1),round(st.mean(r["cash_after_shop"] for r in rs),1),
        round(st.mean(r["score"] for r in ok),1) if ok else "",round(st.mean(r["walked"] for r in rs),2),round(st.mean(r["quits"] for r in rs),2),round(100*st.mean(r["jo_working"] for r in rs),1)])
