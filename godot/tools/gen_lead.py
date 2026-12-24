#!/usr/bin/env python3
"""Лідерство військ, що продаються, — за силою БАЗОВОЇ одиниці (здоров'я, захист, шкода, атака, постріли, швидкість,
здібності). Еволюції ★–★★★ займають і коштують стільки ж, скільки їхня база. Військам без ціни вона рахується за силою.
Чорним драконам і кістяним снайперам числа задано вручну; звірі-компаньйони, облогові машини, брама й вежа — не для продажу.
Запуск з теки godot: python3 tools/gen_lead.py"""
import json, math
P = 'data/game.json'
A, B = 0.44, 1.17          # лідерство = A * сила^B (підібрано так, щоб середнє лишилося колишнім)
AB = {'fly': 1.08, 'magic': 1.9, 'healer': 1.4, 'twice': 1.18, 'double': 1.5, 'breath': 1.15, 'regen': 1.10, 'drain': 1.15, 'noret': 1.10,
      'charge': 1.05, 'cleave': 1.10, 'stun': 1.08, 'aura': 1.08, 'poison': 1.06, 'evade': 1.06, 'tough': 1.10, 'pierce': 1.06, 'crit': 1.06,
      'counter': 1.06, 'rage': 1.06, 'shieldwall': 1.05, 'fearless': 1.02, 'holy': 1.03, 'sniper': 1.10}
C, D = 0.78, 1.428         # ціна = C * сила^D (регресія за військами, що вже мали ціну)
FIX = {'dragon': (400, 3000), 'boneshot': (2, 40)}   # снайпери — основа некромантії, тому легкі
SKIP = {'captain', 'gate', 'tower', 'ram', 'catapult', 'porcupine', 'wolf_alpha', 'porcupine_king'}
def price(u):
    v = C * power(u) ** D
    return 5 * max(1, round(v / 5))
def power(u):
    k = 1.0
    for a in u.get('ab', []): k *= AB.get(a, 1)
    s = math.sqrt(u['hp'] * (1 + u['d'] * .05) * sum(u['dmg']) / 2 * (1 + u['a'] * .05) * k)
    return s * (1.2 if u.get('shots', 0) > 0 else 1) * (1 + .03 * (u['sp'] - 3) + .01 * (u['init'] - 5))
def lead(u):
    v = A * power(u) ** B
    return max(2, round(v)) if v < 30 else 5 * round(v / 5)
if __name__ == '__main__':
    d = json.load(open(P, encoding='utf-8')); U = d['units']; ch = []
    for k, u in U.items():
        if u.get('stage') or u.get('pet') or k in SKIP: continue
        if u['price'] <= 0: u['price'] = price(u); print('нова ціна', k, u['n'], u['price'])
        n = lead(u)
        if k in FIX: n, u['price'] = FIX[k]
        ch.append((n / max(1, u['lead']), k, u['n'], u['lead'], n)); u['lead'] = n
    for u in U.values():
        u.pop('val', None)
        if u.get('stage') and U[u['root']]['price'] > 0: u['lead'] = U[u['root']]['lead']; u['price'] = U[u['root']]['price']
    json.dump(d, open(P, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    ch.sort()
    print('середнє відношення %.2f' % math.exp(sum(math.log(c[0]) for c in ch) / len(ch)))
    for c in ch: print('%.2f %s %s %d→%d' % c)
