:param ids => [ 'O75496','P15927','P17980','P25786','P25787','P30260','P49642','P60896','P62987','Q13156','Q16186','Q7L590','Q8NHZ8','Q99460','Q9H1A4','Q9UJX5','Q9UM13' ];
MATCH (p1:Protein)-[r]-(p2:Protein)
WHERE p1.id IN $ids AND p2.id IN $ids AND id(p1) < id(p2)
RETURN p1, r, p2;

