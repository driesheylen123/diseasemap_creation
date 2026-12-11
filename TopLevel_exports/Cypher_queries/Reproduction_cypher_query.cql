:param ids => [ 'P12644','P15291','P21754','Q12836','Q12889','Q6N021','Q8IYV9','Q9H9S0' ];
MATCH (p1:Protein)-[r]-(p2:Protein)
WHERE p1.id IN $ids AND p2.id IN $ids AND id(p1) < id(p2)
RETURN p1, r, p2;

