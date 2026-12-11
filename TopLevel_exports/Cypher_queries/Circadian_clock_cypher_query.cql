:param ids => [ 'O00327' ];
MATCH (p1:Protein)-[r]-(p2:Protein)
WHERE p1.id IN $ids AND p2.id IN $ids AND id(p1) < id(p2)
RETURN p1, r, p2;

