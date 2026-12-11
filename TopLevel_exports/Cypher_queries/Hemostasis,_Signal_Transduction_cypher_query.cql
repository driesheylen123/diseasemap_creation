:param ids => [ 'O75912','P02671','P02679','P02751','P04275','P12931','P23743','P62834','Q04759','Q13574','Q14643','Q16760','Q7LDG7','Q7Z5R6','Q86XP1','Q99685','Q9Y6T7' ];
MATCH (p1:Protein)-[r]-(p2:Protein)
WHERE p1.id IN $ids AND p2.id IN $ids AND id(p1) < id(p2)
RETURN p1, r, p2;

