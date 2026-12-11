:param ids => [ 'O75521-2','P04040','P09110','P0C024','P21549','P22307','P34913','P35228','P35914','P62837','P62987','Q15067','Q6FIF0','Q93008','Q9BY49','Q9UJM8' ];
MATCH (p1:Protein)-[r]-(p2:Protein)
WHERE p1.id IN $ids AND p2.id IN $ids AND id(p1) < id(p2)
RETURN p1, r, p2;

