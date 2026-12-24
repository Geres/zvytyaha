#!/usr/bin/env python3
"""Боси рогалика: 6 володінь по 5 босів, у кожного свій трофей; 5 трофеїв одного володіння складають комплект.
Пише data/bosses.json і додає трофеї та комплекти в data/items.json. Запуск з теки godot: python3 tools/gen_bosses.py"""
import json
ic = json.load(open('data/skill_icons.json')); I = json.load(open('data/items.json')); U = json.load(open('data/game.json'))['units']
# володіння: назва, колір, поклик (режим фаз бою), почет, бонуси комплекту за 2 / 3 / 5 речей, боси
# бос: загін-основа, ім'я, трофей (ід., назва, слот, значок, бонуси)
C = {
 'necro': ('Некрополь', '#8a7ab8', 'necro', ['skeleton', 'skelbow', 'ghoul', 'wraith', 'graveknight', 'necromancer'],
  {'spell': .12}, {'mana': 20, 'int': 3}, {'spell': .35, 'hhp': 400, 'drain': 1}, [
  ('bonedragon', 'Кістяний дракон', 'rg_tr_bone', None),
  ('lich', 'Верховний ліч', 'rg_tr_lich', None),
  ('vampire', 'Князь Упир', 'rg_tr_vamp', ('Плащ князя упирів', 'cloak', 'hood', {'def': 4, 'hatk': 8, 'crit': .05})),
  ('deathknight', 'Лицар без голови', 'rg_tr_death', ('Меч безголового лицаря', 'weapon', 'decapitation', {'atk': 7, 'hatk': 10})),
  ('mummy', 'Проклятий фараон', 'rg_tr_mummy', ('Скарабей фараона', 'charm', 'ankh', {'hhp': 350, 'mana': 15, 'gold': .1}))]),
 'drake': ('Драконяче гніздо', '#c0502a', 'drake', ['drake', 'dragonkin', 'wyvern', 'hatchling', 'raptor'],
  {'atk': 3}, {'crit': .1}, {'atk': 6, 'def': 4, 'hdmg': .4}, [
  ('reddragon', 'Вогняний дракон', 'rg_tr_red', None),
  ('greendragon', 'Отруйний Змій', 'rg_tr_green', ('Пазурі отруйного Змія', 'gloves', 'claw-slashes', {'atk': 5, 'crit': .08})),
  ('golddragon', 'Золотий дракон-скнара', 'rg_tr_gold', ('Щит із золотої луски', 'shield', 'round-shield', {'def': 5, 'gold': .2, 'hdef': 8})),
  ('frostdragon', 'Крижаний дракон', 'rg_tr_frost', ('Крижані чоботи', 'boots', 'snowing', {'hspd': 2, 'def': 3, 'spd': 1})),
  ('wyvern', 'Матір віверн', 'rg_tr_wyvern', ('Крила матері віверн', 'shoulder', 'dragon-head', {'atk': 4, 'def': 3, 'spd': 1}))]),
 'swamp': ('Чорні болота', '#4a8a5a', 'swamp', ['lizard', 'lizthrow', 'crocrider', 'naga', 'basilisk', 'cavefrog'],
  {'def': 3}, {'hhp': 350}, {'def': 8, 'hdef': 25, 'hhp': 300}, [
  ('hydra', 'Гідра', 'rg_tr_hydra', None),
  ('kingbasilisk', 'Король василісків', 'rg_tr_basil', ('Пояс короля василісків', 'belt', 'crown', {'hhp': 300, 'def': 4, 'lead': 80})),
  ('seaserp', 'Морський Змій', 'rg_tr_serp', ('Наручі Морського Змія', 'bracers', 'fire-wave', {'hatk': 14, 'hhp': 250})),
  ('snapper', 'Черепаха-гора', 'rg_tr_turtle', ('Панцир Черепахи-гори', 'shield', 'stone-block', {'def': 7, 'hdef': 12})),
  ('mushroom', 'Король гриболюдів', 'rg_tr_shroom', ('Капелюх короля грибів', 'helm', 'imperial-crown', {'int': 4, 'mana': 20, 'xp': .1}))]),
 'abyss': ('Безодня', '#a02a4a', 'abyss', ['imp', 'hound', 'fiend', 'hellcaster', 'succubus', 'demon'],
  {'hatk': 14}, {'atk': 3}, {'crit': .2, 'hatk': 35, 'spd': 1}, [
  ('pitlord', 'Повелитель пекла', 'rg_tr_pit', ('Сокира Повелителя пекла', 'weapon', 'crossed-axes', {'atk': 8, 'hdmg': .2})),
  ('archdevil', 'Архідиявол Морок', 'rg_tr_devil', ('Мантія Мороку', 'cloak', 'all-seeing-eye', {'spell': .25, 'def': 3, 'mana': 15})),
  ('cerberus', 'Цербер-вартовий', 'rg_tr_cerb', ('Нашийник Цербера', 'amulet', 'fire-ring', {'atk': 4, 'crit': .06, 'hatk': 6})),
  ('nightmare', 'Огир Жах', 'rg_tr_mare', ('Огир Жах', 'mount', 'sprint', {'spd': 1, 'atk': 3, 'hspd': 2})),
  ('shadowdemon', 'Тінь безодні', 'rg_tr_shade', ('Перстень тіні', 'ring', 'angry-eyes', {'crit': .12, 'hatk': 8}))]),
 'giant': ('Гори велетнів', '#b08040', 'giant', ['orc', 'ogre', 'troll', 'orcchamp', 'orcbow', 'boarrider'],
  {'lead': 100}, {'atk': 2, 'def': 2}, {'lead': 350, 'hhp': 500}, [
  ('cyclops', 'Циклоп Одноок', 'rg_tr_cyclop', ('Око Циклопа', 'charm', 'bullseye', {'rng': .25, 'crit': .06})),
  ('troll', 'Король тролів', 'rg_tr_troll', ('Пояс короля тролів', 'belt', 'biceps', {'lead': 180, 'hhp': 250})),
  ('giant', 'Велетень Гуркіт', 'rg_tr_giant', ('Чоботи Гуркота', 'boots', 'boot-stomp', {'atk': 3, 'def': 3, 'hhp': 200})),
  ('mammoth', 'Прадавній мамонт', 'rg_tr_mammoth', ('Стяг із бивня мамонта', 'banner', 'knight-banner', {'lead': 200, 'atk': 2})),
  ('orcjugger', 'Руйнівник Гар', 'rg_tr_gar', ('Наплічники Гара', 'shoulder', 'mailed-fist', {'atk': 6, 'hatk': 8}))]),
 'wood': ('Праліс', '#5a9a3a', 'wild', ['wolf', 'boar', 'spider', 'treant', 'dryad', 'panther'],
  {'xp': .15}, {'shots': 2, 'mana': 10}, {'spd': 2, 'rng': .25, 'gold': .3}, [
  ('ent', 'Дух Пралісу', 'rg_tr_ent', ('Обладунок із живої кори', 'armor', 'oak', {'def': 6, 'hhp': 250})),
  ('golem', "Кам'яний вартовий", 'rg_tr_golem', ("Кам'яні наручі", 'bracers', 'stone-tower', {'hdef': 15, 'def': 3})),
  ('spider', 'Павучиха-мати', 'rg_tr_spider', ('Кокон Павучихи-матері', 'relic', 'vine-whip', {'spd': 1, 'int': 3, 'gold': .1})),
  ('roc', 'Птах Рух', 'rg_tr_roc', ('Пір’я птаха Рух', 'medal', 'eagle-head', {'shots': 3, 'rng': .15})),
  ('frostwitch', 'Відьма Завірюха', 'rg_tr_witch', ('Серце Завірюхи', 'amulet', 'ice-spell-cast', {'spell': .25, 'mana': 25}))])}
def svg(glyph, bg):
    p = ic[glyph]; p = p if p.lstrip().startswith('<') else '<path d="%s"/>' % p
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="-16 -16 32 32"><circle r="15" fill="%s" stroke="#2a0a00" stroke-width="1.2"/>'
            '<circle r="12.6" fill="none" stroke="#ffd24a" stroke-opacity="0.8" stroke-width="1.0"/><g fill="#fff2d0" transform="translate(-11 -11) scale(0.043)">%s</g></svg>') % (bg, p)
out = {'clans': {}, 'bosses': {}}
for cid, (cn, col, mode, kin, b2, b3, b5, bosses) in C.items():
    assert len(bosses) == 5 and all(k in U for k in kin), cid
    out['clans'][cid] = {'n': cn, 'c': col, 'mode': mode, 'kin': kin}
    slots = []
    for unit, name, item, new in bosses:
        assert unit in U, unit
        if new:
            n, slot, gl, fx = new
            I['items'][item] = {'n': n, 'slot': slot, 'tier': 4, 'fx': fx, 'boss': True, 'svg': svg(gl, col)}
        I['items'][item]['set'] = 'rg_' + cid; slots.append(I['items'][item]['slot'])
        out['bosses'][unit] = {'n': name, 'item': item, 'clan': cid}
    assert len(set(slots)) == 5, (cid, slots)
    I['sets']['rg_' + cid] = {'n': cn, 'c': col, 'b2': b2, 'b3': b3, 'b5': b5, 'slots': slots}
assert len(out['bosses']) == 30
json.dump(out, open('data/bosses.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
json.dump(I, open('data/items.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
print('босів', len(out['bosses']), 'речей', len(I['items']), 'комплектів', len(I['sets']))
