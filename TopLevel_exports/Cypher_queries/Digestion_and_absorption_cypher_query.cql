:param ids => [ 'O43280','P04118','P07098','P09923','P16233','P25092','P54315','Q02747','Q13231' ];
MATCH (p1:Protein)-[r]-(p2:Protein)
WHERE p1.id IN $ids AND p2.id IN $ids AND id(p1) < id(p2)
RETURN p1, r, p2;

