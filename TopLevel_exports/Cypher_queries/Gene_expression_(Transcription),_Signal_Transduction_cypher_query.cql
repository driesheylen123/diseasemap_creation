:param ids => [ 'P05121','P09874','P09958','P12757','P35813','P42224-1','P62987','P84022','Q15583','Q15796','Q93008','Q96PU5','Q9HAU4','Q9UN42' ];
MATCH (p1:Protein)-[r]-(p2:Protein)
WHERE p1.id IN $ids AND p2.id IN $ids AND id(p1) < id(p2)
RETURN p1, r, p2;

